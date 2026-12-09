from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
import csv
import io
import logging
from typing import Literal
from pathlib import PurePosixPath
from urllib.parse import quote

import jwt
from fastapi import APIRouter, Depends, File, Form, HTTPException, Response, UploadFile, status
from openai import OpenAIError
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.api.deps import get_current_user, require_college_record, require_roles
from app.core.config import settings
from app.core.learning_tools import (
    LearningOutputError,
    MaterialTextError,
    extract_material_text,
    generate_learning_content,
    generate_tutor_answer,
    retrieve_relevant_chunks,
    split_material_chunks,
)
from app.core.passwords import hash_password
from app.core.security import create_access_token, verify_password
from app.db.session import get_db
from app.models import (
    AcademicTerm, Assignment, AssignmentSubmission, Assessment, Attendance, College, Course, CourseMaterial, CourseOffering, Department,
    CourseSession, Enrollment, FeeInvoice, Grade, MaterialChunk, Notice, Program, ProgramEnrollment, User,
)
from app.schemas import (
    AssessmentIn, AttendanceBatchIn, AttendanceIn, CourseIn, CourseOut, DepartmentIn, DepartmentOut,
    EnrollmentIn, EnrollmentOut, GradeIn, GradeOut, LoginIn, OfferingIn,
    OfferingOut, ProgramIn, ProgramOut, SessionIn, SessionOut, TermIn, TermOut,
    TokenOut, UserCreate, UserOut, UserUpdate, InvoiceIn, NoticeIn, ProgramEnrollmentIn, ProgramEnrollmentOut,
    PasswordChangeIn, AdminPasswordResetIn,
    AttendanceQrCreateIn, AttendanceCheckInIn, AttendanceQrOut,
    LearningToolIn,
    TutorQuestionIn,
    CollegeOut,
    FacultyAssignmentIn,
)

router = APIRouter(prefix="/api/v1")
logger = logging.getLogger(__name__)
manager = Depends(require_roles("admin", "registrar"))
_MATERIAL_MAX_BYTES = 20 * 1024 * 1024
_MATERIAL_TYPES = {
    ".pdf": "application/pdf",
    ".txt": "text/plain",
    ".doc": "application/msword",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    ".ppt": "application/vnd.ms-powerpoint",
    ".pptx": "application/vnd.openxmlformats-officedocument.presentationml.presentation",
}
_ASSIGNMENT_TYPES = {
    **_MATERIAL_TYPES,
    ".zip": "application/zip",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
}


@router.post("/auth/login", response_model=TokenOut)
def login(data: LoginIn, db: Session = Depends(get_db)):
    user = db.scalar(select(User).join(College).where(User.email == data.email, College.code == data.college_code))
    if user is None or not user.active or not verify_password(data.password, user.password_hash):
        raise HTTPException(status_code=401, detail="Invalid email or password")
    return TokenOut(access_token=create_access_token(user.id, user.role, user.college_id), user=user)


@router.get("/auth/me", response_model=UserOut)
def me(user: User = Depends(get_current_user)):
    return user


@router.post("/auth/change-password", status_code=204)
def change_password(
    data: PasswordChangeIn,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    if not verify_password(data.current_password, user.password_hash):
        raise HTTPException(status_code=400, detail="Current password is incorrect")
    user.password_hash = hash_password(data.new_password)
    db.commit()


@router.get("/users", response_model=list[UserOut])
def list_users(user: User = manager, db: Session = Depends(get_db)):
    return db.scalars(select(User).where(User.college_id == user.college_id).order_by(User.full_name)).all()


@router.post("/users", response_model=UserOut, status_code=201)
def create_user(data: UserCreate, user: User = manager, db: Session = Depends(get_db)):
    if data.role == "student" and not data.student_number:
        raise HTTPException(status_code=422, detail="Student number is required for students")
    return _create(db, User(college_id=user.college_id, email=data.email, full_name=data.full_name,
                            password_hash=hash_password(data.password), role=data.role,
                            student_number=data.student_number, erp_id=data.erp_id,
                            admission_number=data.admission_number, roll_number=data.roll_number))


@router.patch("/users/{user_id}", response_model=UserOut)
def update_user(user_id: int, data: UserUpdate, user: User = manager, db: Session = Depends(get_db)):
    if not data.model_fields_set:
        raise HTTPException(status_code=422, detail="At least one field is required")
    values = data.model_dump(exclude_unset=True)
    if any(values.get(field) is None for field in ("full_name", "email", "active") if field in values):
        raise HTTPException(status_code=422, detail="Name, email, and active status cannot be empty")

    target = require_college_record(db.get(User, user_id), user)
    if target.id == user.id and values.get("active") is False:
        raise HTTPException(status_code=422, detail="You cannot deactivate your own account")
    if target.role == "student" and values.get("student_number", target.student_number) is None:
        raise HTTPException(status_code=422, detail="Student number is required for students")
    if target.role == "admin" and values.get("active") is False and target.active:
        active_admins = db.scalar(
            select(func.count(User.id)).where(
                User.college_id == user.college_id,
                User.role == "admin",
                User.active.is_(True),
            )
        )
        if active_admins <= 1:
            raise HTTPException(status_code=409, detail="The college must have an active administrator")

    for field, value in values.items():
        setattr(target, field, value)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=409, detail="A user with these values already exists") from None
    db.refresh(target)
    return target


@router.post("/users/{user_id}/password", status_code=204)
def admin_reset_password(
    user_id: int,
    data: AdminPasswordResetIn,
    user: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    target = require_college_record(db.get(User, user_id), user)
    if target.id == user.id:
        raise HTTPException(status_code=422, detail="Use your profile to change your own password")
    target.password_hash = hash_password(data.new_password)
    db.commit()


@router.get("/departments", response_model=list[DepartmentOut])
def list_departments(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    return db.scalars(select(Department).where(Department.college_id == user.college_id).order_by(Department.name)).all()


@router.get("/colleges", response_model=list[CollegeOut])
def list_colleges(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    return db.scalars(select(College).where(College.id == user.college_id)).all()


@router.post("/departments", response_model=DepartmentOut, status_code=201)
def create_department(data: DepartmentIn, user: User = manager, db: Session = Depends(get_db)):
    return _create(db, Department(college_id=user.college_id, **data.model_dump()))


@router.get("/programs", response_model=list[ProgramOut])
def list_programs(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    return db.scalars(select(Program).where(Program.college_id == user.college_id).order_by(Program.name)).all()


@router.post("/programs", response_model=ProgramOut, status_code=201)
def create_program(data: ProgramIn, user: User = manager, db: Session = Depends(get_db)):
    require_college_record(db.get(Department, data.department_id), user)
    return _create(db, Program(college_id=user.college_id, **data.model_dump()))


@router.get("/program-enrollments", response_model=list[ProgramEnrollmentOut])
def list_program_enrollments(user: User = manager, db: Session = Depends(get_db)):
    return db.scalars(select(ProgramEnrollment).where(ProgramEnrollment.college_id == user.college_id)).all()


@router.post("/program-enrollments", response_model=ProgramEnrollmentOut, status_code=201)
def enroll_program(data: ProgramEnrollmentIn, user: User = manager, db: Session = Depends(get_db)):
    program = require_college_record(db.get(Program, data.program_id), user)
    student = require_college_record(db.get(User, data.student_id), user)
    if student.role != "student":
        raise HTTPException(status_code=422, detail="Program enrollment requires a student account")
    if db.scalar(select(ProgramEnrollment.id).where(
        ProgramEnrollment.program_id == program.id,
        ProgramEnrollment.student_id == student.id,
    )) is not None:
        raise HTTPException(status_code=409, detail="Student is already assigned to this program")
    return _create(db, ProgramEnrollment(college_id=user.college_id, **data.model_dump()))


@router.get("/terms", response_model=list[TermOut])
def list_terms(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    return db.scalars(select(AcademicTerm).where(AcademicTerm.college_id == user.college_id).order_by(AcademicTerm.starts_on.desc())).all()


@router.post("/terms", response_model=TermOut, status_code=201)
def create_term(data: TermIn, user: User = manager, db: Session = Depends(get_db)):
    return _create(db, AcademicTerm(college_id=user.college_id, **data.model_dump()))


@router.get("/courses", response_model=list[CourseOut])
def list_courses(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    return db.scalars(select(Course).where(Course.college_id == user.college_id).order_by(Course.code)).all()


@router.post("/courses", response_model=CourseOut, status_code=201)
def create_course(data: CourseIn, user: User = manager, db: Session = Depends(get_db)):
    require_college_record(db.get(Department, data.department_id), user)
    return _create(db, Course(college_id=user.college_id, **data.model_dump()))


@router.get("/offerings", response_model=list[OfferingOut])
def list_offerings(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    query = select(CourseOffering, Course, AcademicTerm).join(Course, CourseOffering.course_id == Course.id).join(AcademicTerm, CourseOffering.term_id == AcademicTerm.id).where(CourseOffering.college_id == user.college_id)
    if user.role == "faculty":
        query = query.where(CourseOffering.faculty_id == user.id)
    elif user.role == "student":
        query = query.join(Enrollment).where(Enrollment.student_id == user.id, Enrollment.status == "enrolled")
    return [
        {"id": offering.id, "course_id": offering.course_id, "term_id": offering.term_id,
         "faculty_id": offering.faculty_id, "section": offering.section, "room": offering.room,
         "capacity": offering.capacity, "course_code": course.code, "course_title": course.title,
         "term_name": term.name}
        for offering, course, term in db.execute(query.order_by(CourseOffering.id)).all()
    ]


@router.post("/offerings", response_model=OfferingOut, status_code=201)
def create_offering(data: OfferingIn, user: User = manager, db: Session = Depends(get_db)):
    require_college_record(db.get(Course, data.course_id), user)
    require_college_record(db.get(AcademicTerm, data.term_id), user)
    faculty = require_college_record(db.get(User, data.faculty_id), user)
    if faculty.role != "faculty" or not faculty.active:
        raise HTTPException(status_code=422, detail="Assigned user must be an active faculty member")
    offering = _create(db, CourseOffering(college_id=user.college_id, **data.model_dump()))
    return _offering_out(offering, db.get(Course, offering.course_id), db.get(AcademicTerm, offering.term_id))


@router.patch("/offerings/{offering_id}/faculty", response_model=OfferingOut)
def assign_offering_faculty(
    offering_id: int,
    data: FacultyAssignmentIn,
    user: User = manager,
    db: Session = Depends(get_db),
):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if data.faculty_id is not None:
        faculty = require_college_record(db.get(User, data.faculty_id), user)
        if faculty.role != "faculty" or not faculty.active:
            raise HTTPException(status_code=422, detail="Assigned user must be an active faculty member")
    offering.faculty_id = data.faculty_id
    db.commit()
    db.refresh(offering)
    return _offering_out(
        offering,
        db.get(Course, offering.course_id),
        db.get(AcademicTerm, offering.term_id),
    )


@router.post("/enrollments", response_model=EnrollmentOut, status_code=201)
def enroll_student(data: EnrollmentIn, user: User = manager, db: Session = Depends(get_db)):
    offering = require_college_record(db.scalar(select(CourseOffering).where(
        CourseOffering.id == data.offering_id, CourseOffering.college_id == user.college_id,
    ).with_for_update()), user)
    student = require_college_record(db.get(User, data.student_id), user)
    if student.role != "student":
        raise HTTPException(status_code=422, detail="Enrollment requires a student account")
    if db.scalar(select(Enrollment.id).where(
        Enrollment.offering_id == offering.id,
        Enrollment.student_id == student.id,
    )) is not None:
        raise HTTPException(status_code=409, detail="Student is already enrolled in this course offering")
    current = db.query(Enrollment).filter_by(offering_id=offering.id, status="enrolled").count()
    if current >= offering.capacity:
        raise HTTPException(status_code=409, detail="Course offering is full")
    return _create(db, Enrollment(college_id=user.college_id, **data.model_dump()))


@router.get("/enrollments", response_model=list[EnrollmentOut])
def list_enrollments(user: User = manager, db: Session = Depends(get_db)):
    return db.scalars(
        select(Enrollment)
        .where(Enrollment.college_id == user.college_id)
        .order_by(Enrollment.id.desc())
    ).all()


@router.get("/offerings/{offering_id}/sessions", response_model=list[SessionOut])
def list_sessions(offering_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if user.role == "faculty" and offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    if user.role == "student" and db.scalar(select(Enrollment.id).where(
        Enrollment.offering_id == offering.id,
        Enrollment.student_id == user.id,
        Enrollment.status == "enrolled",
    )) is None:
        raise HTTPException(status_code=403, detail="You are not enrolled in this offering")
    return db.scalars(select(CourseSession).where(CourseSession.offering_id == offering.id).order_by(CourseSession.weekday, CourseSession.starts_at)).all()


@router.get("/offerings/{offering_id}/enrollments")
def list_offering_enrollments(offering_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if user.role == "faculty" and offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    if user.role == "student":
        raise HTTPException(status_code=403, detail="Student roster access is restricted")
    rows = db.execute(select(Enrollment, User).join(User, Enrollment.student_id == User.id).where(
        Enrollment.college_id == user.college_id, Enrollment.offering_id == offering.id,
    ).order_by(User.full_name)).all()
    return [{"id": enrollment.id, "student_id": student.id, "student_number": student.student_number,
             "full_name": student.full_name, "email": student.email, "status": enrollment.status}
            for enrollment, student in rows]


@router.post("/offerings/{offering_id}/sessions", response_model=SessionOut, status_code=201)
def create_session(offering_id: int, data: SessionIn, user: User = manager, db: Session = Depends(get_db)):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    _check_session_conflicts(db, user, offering, data)
    return _create(db, CourseSession(college_id=user.college_id, offering_id=offering.id, **data.model_dump()))


@router.patch("/sessions/{session_id}", response_model=SessionOut)
def update_session(session_id: int, data: SessionIn, user: User = manager, db: Session = Depends(get_db)):
    session = require_college_record(db.get(CourseSession, session_id), user)
    offering = require_college_record(db.get(CourseOffering, session.offering_id), user)
    _check_session_conflicts(db, user, offering, data, exclude_id=session.id)
    for field, value in data.model_dump().items():
        setattr(session, field, value)
    db.commit()
    db.refresh(session)
    return session


@router.delete("/sessions/{session_id}", status_code=204)
def delete_session(session_id: int, user: User = manager, db: Session = Depends(get_db)):
    session = require_college_record(db.get(CourseSession, session_id), user)
    db.delete(session)
    db.commit()


def _check_session_conflicts(db: Session, user: User, offering: CourseOffering,
                             data: SessionIn, exclude_id: int | None = None) -> None:
    conditions = [
        CourseSession.college_id == user.college_id,
        CourseSession.weekday == data.weekday,
        CourseSession.starts_at < data.ends_at,
        CourseSession.ends_at > data.starts_at,
    ]
    if exclude_id is not None:
        conditions.append(CourseSession.id != exclude_id)
    existing_sessions = db.execute(
        select(CourseSession, CourseOffering)
        .join(CourseOffering, CourseSession.offering_id == CourseOffering.id)
        .where(*conditions)
    ).all()
    requested_room = data.room or offering.room
    for existing, existing_offering in existing_sessions:
        if existing.offering_id == offering.id:
            reason = "This course offering already has a class at this time"
        elif requested_room and (existing.room or existing_offering.room) == requested_room:
            reason = "This room already has a class at this time"
        elif offering.faculty_id and existing_offering.faculty_id == offering.faculty_id:
            reason = "This faculty member already has a class at this time"
        else:
            continue
        raise HTTPException(status_code=409, detail=reason)


@router.get("/reports/{report_type}.csv")
def export_report(report_type: Literal["attendance", "enrollments", "grades", "invoices"],
                  user: User = manager, db: Session = Depends(get_db)):
    if report_type == "attendance":
        headers = ["date", "student_number", "student", "course_code", "course_title", "section", "status"]
        rows = db.execute(select(Attendance.attended_on, User.student_number, User.full_name,
                                 Course.code, Course.title, CourseOffering.section, Attendance.status)
            .join(Enrollment, Attendance.enrollment_id == Enrollment.id)
            .join(User, Enrollment.student_id == User.id)
            .join(CourseOffering, Enrollment.offering_id == CourseOffering.id)
            .join(Course, CourseOffering.course_id == Course.id)
            .where(Attendance.college_id == user.college_id)).all()
    elif report_type == "enrollments":
        headers = ["student_number", "student", "course_code", "course_title", "term", "section", "status"]
        rows = db.execute(select(User.student_number, User.full_name, Course.code, Course.title,
                                 AcademicTerm.name, CourseOffering.section, Enrollment.status)
            .join(Enrollment, Enrollment.student_id == User.id)
            .join(CourseOffering, Enrollment.offering_id == CourseOffering.id)
            .join(Course, CourseOffering.course_id == Course.id)
            .join(AcademicTerm, CourseOffering.term_id == AcademicTerm.id)
            .where(Enrollment.college_id == user.college_id)).all()
    elif report_type == "grades":
        headers = ["student_number", "student", "course_code", "term", "assessment", "score", "max_score", "due_on"]
        rows = db.execute(select(User.student_number, User.full_name, Course.code, AcademicTerm.name,
                                 Assessment.title, Grade.score, Assessment.max_score, Assessment.due_on)
            .join(Enrollment, Grade.enrollment_id == Enrollment.id)
            .join(User, Enrollment.student_id == User.id)
            .join(Assessment, Grade.assessment_id == Assessment.id)
            .join(CourseOffering, Assessment.offering_id == CourseOffering.id)
            .join(Course, CourseOffering.course_id == Course.id)
            .join(AcademicTerm, CourseOffering.term_id == AcademicTerm.id)
            .where(Grade.college_id == user.college_id)).all()
    else:
        headers = ["student_number", "student", "email", "term", "description", "amount", "due_on", "status"]
        rows = db.execute(select(User.student_number, User.full_name, User.email, AcademicTerm.name,
                                 FeeInvoice.description, FeeInvoice.amount, FeeInvoice.due_on, FeeInvoice.status)
            .join(User, FeeInvoice.student_id == User.id)
            .join(AcademicTerm, FeeInvoice.term_id == AcademicTerm.id)
            .where(FeeInvoice.college_id == user.college_id)).all()
    output = io.StringIO(newline="")
    writer = csv.writer(output)
    writer.writerow(headers)
    for row in rows:
        writer.writerow([("'" + str(value) if isinstance(value, str) and value.lstrip().startswith(("=", "+", "-", "@", "\t", "\r")) else value)
                         for value in row])
    return Response("\ufeff" + output.getvalue(), media_type="text/csv; charset=utf-8",
                    headers={"Content-Disposition": f'attachment; filename="{report_type}.csv"'})


@router.get("/me/grades")
def my_grades(user: User = Depends(require_roles("student")), db: Session = Depends(get_db)):
    rows = db.execute(select(Grade, Assessment, Course).join(
        Enrollment, Grade.enrollment_id == Enrollment.id,
    ).join(Assessment, Grade.assessment_id == Assessment.id).join(
        CourseOffering, Assessment.offering_id == CourseOffering.id,
    ).join(Course, CourseOffering.course_id == Course.id).where(
        Enrollment.student_id == user.id, Grade.college_id == user.college_id,
    ).order_by(Assessment.due_on.desc().nullslast(), Assessment.id.desc())).all()
    return [{"assessment_id": grade.assessment_id, "assessment_title": assessment.title,
             "course_code": course.code, "course_title": course.title,
             "score": grade.score, "max_score": assessment.max_score,
             "due_on": assessment.due_on}
            for grade, assessment, course in rows]


@router.get("/me/transcript")
def my_transcript(user: User = Depends(require_roles("student")), db: Session = Depends(get_db)):
    rows = db.execute(select(Enrollment, Course, AcademicTerm, Assessment, Grade).join(
        CourseOffering, Enrollment.offering_id == CourseOffering.id,
    ).join(Course, CourseOffering.course_id == Course.id).join(
        AcademicTerm, CourseOffering.term_id == AcademicTerm.id,
    ).outerjoin(Assessment, Assessment.offering_id == CourseOffering.id).outerjoin(
        Grade, (Grade.assessment_id == Assessment.id) & (Grade.enrollment_id == Enrollment.id),
    ).where(Enrollment.student_id == user.id, Enrollment.college_id == user.college_id)
        .order_by(AcademicTerm.starts_on.desc(), Course.code, Assessment.id)).all()
    courses = {}
    for enrollment, course, term, assessment, grade in rows:
        record = courses.setdefault(enrollment.id, {
            "enrollment_id": enrollment.id, "course_code": course.code,
            "course_title": course.title, "credits": course.credits,
            "term_name": term.name, "enrollment_status": enrollment.status,
            "earned": 0, "possible": 0, "percentage": None, "assessments": [],
        })
        if assessment is not None and grade is not None:
            record["earned"] += grade.score
            record["possible"] += assessment.max_score
            record["assessments"].append({
                "title": assessment.title, "score": grade.score,
                "max_score": assessment.max_score, "due_on": assessment.due_on,
            })
    for record in courses.values():
        if record["possible"]:
            record["percentage"] = round(float(record["earned"] * 100 / record["possible"]), 2)
    return list(courses.values())


@router.get("/me/attendance")
def my_attendance(user: User = Depends(require_roles("student")), db: Session = Depends(get_db)):
    rows = db.execute(select(Attendance, Course, CourseOffering.section).join(
        Enrollment, Attendance.enrollment_id == Enrollment.id,
    ).join(CourseOffering, Enrollment.offering_id == CourseOffering.id).join(
        Course, CourseOffering.course_id == Course.id,
    ).where(Enrollment.student_id == user.id, Attendance.college_id == user.college_id)
        .order_by(Attendance.attended_on.desc())).all()
    return [{"id": row.id, "enrollment_id": row.enrollment_id, "attended_on": row.attended_on,
             "status": row.status, "course_code": course.code, "course_title": course.title,
             "section": section} for row, course, section in rows]


@router.get("/me/programs")
def my_programs(user: User = Depends(require_roles("student")), db: Session = Depends(get_db)):
    rows = db.execute(select(ProgramEnrollment, Program).join(Program, ProgramEnrollment.program_id == Program.id).where(
        ProgramEnrollment.student_id == user.id, ProgramEnrollment.college_id == user.college_id,
    )).all()
    return [{"id": enrollment.id, "program_id": program.id, "code": program.code,
             "name": program.name, "started_on": enrollment.started_on, "status": enrollment.status}
            for enrollment, program in rows]


@router.get("/me/schedule")
def my_schedule(user: User = Depends(require_roles("student")), db: Session = Depends(get_db)):
    rows = db.execute(select(CourseSession, Course, AcademicTerm, CourseOffering.section).join(
        CourseOffering, CourseSession.offering_id == CourseOffering.id,
    ).join(Course, CourseOffering.course_id == Course.id).join(
        AcademicTerm, CourseOffering.term_id == AcademicTerm.id,
    ).join(Enrollment, Enrollment.offering_id == CourseOffering.id).where(
        Enrollment.student_id == user.id, Enrollment.status == "enrolled",
        CourseSession.college_id == user.college_id,
    ).order_by(CourseSession.weekday, CourseSession.starts_at)).all()
    return [{"weekday": session.weekday, "starts_at": session.starts_at, "ends_at": session.ends_at,
             "room": session.room, "course_code": course.code, "course_title": course.title,
             "term_name": term.name, "section": section}
            for session, course, term, section in rows]


@router.get("/me/invoices")
def my_invoices(user: User = Depends(require_roles("student")), db: Session = Depends(get_db)):
    rows = db.scalars(select(FeeInvoice).where(FeeInvoice.student_id == user.id, FeeInvoice.college_id == user.college_id)).all()
    return [{"id": row.id, "term_id": row.term_id, "description": row.description, "amount": row.amount, "due_on": row.due_on, "status": row.status} for row in rows]


@router.get("/invoices")
def list_invoices(user: User = manager, db: Session = Depends(get_db)):
    rows = db.execute(select(FeeInvoice, User, AcademicTerm).join(
        User, FeeInvoice.student_id == User.id,
    ).join(AcademicTerm, FeeInvoice.term_id == AcademicTerm.id).where(
        FeeInvoice.college_id == user.college_id,
        User.college_id == user.college_id,
        AcademicTerm.college_id == user.college_id,
    ).order_by(FeeInvoice.due_on, FeeInvoice.id)).all()
    return [{
        "id": invoice.id,
        "student_name": student.full_name,
        "student_email": student.email,
        "term_name": term.name,
        "description": invoice.description,
        "amount": invoice.amount,
        "due_on": invoice.due_on,
        "status": invoice.status,
    } for invoice, student, term in rows]


@router.post("/invoices", status_code=201)
def create_invoice(data: InvoiceIn, user: User = manager, db: Session = Depends(get_db)):
    student = require_college_record(db.get(User, data.student_id), user)
    require_college_record(db.get(AcademicTerm, data.term_id), user)
    if student.role != "student":
        raise HTTPException(status_code=422, detail="Invoice must be assigned to a student")
    return _create(db, FeeInvoice(college_id=user.college_id, **data.model_dump()))


@router.post("/notices", status_code=201)
def create_notice(data: NoticeIn, user: User = manager, db: Session = Depends(get_db)):
    return _create(db, Notice(college_id=user.college_id, author_id=user.id, **data.model_dump()))


@router.get("/notices")
def list_notices(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    return db.scalars(select(Notice).where(Notice.college_id == user.college_id, Notice.audience.in_(["all", user.role])).order_by(Notice.id.desc())).all()


@router.post("/offerings/{offering_id}/assessments", status_code=201)
def create_assessment(offering_id: int, data: AssessmentIn, user: User = Depends(require_roles("faculty")), db: Session = Depends(get_db)):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    return _create(db, Assessment(college_id=user.college_id, offering_id=offering_id, **data.model_dump()))


@router.get("/offerings/{offering_id}/assessments")
def list_assessments(offering_id: int, user: User = Depends(require_roles("faculty")), db: Session = Depends(get_db)):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    return db.scalars(select(Assessment).where(
        Assessment.college_id == user.college_id, Assessment.offering_id == offering.id,
    ).order_by(Assessment.id)).all()


@router.post("/offerings/{offering_id}/assignments", status_code=201)
async def create_assignment(
    offering_id: int,
    title: str = Form(min_length=2, max_length=200),
    description: str | None = Form(default=None, max_length=10000),
    due_on: date | None = Form(default=None),
    max_score: Decimal = Form(default=Decimal("100"), gt=0, le=10000),
    file: UploadFile | None = File(default=None),
    user: User = Depends(require_roles("faculty")),
    db: Session = Depends(get_db),
):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    clean_title = title.strip()
    if len(clean_title) < 2:
        raise HTTPException(status_code=422, detail="Title must be at least 2 characters")
    content, filename, content_type = await _read_assignment_file(file) if file else (None, None, None)
    assignment = Assignment(
        college_id=user.college_id,
        offering_id=offering.id,
        created_by=user.id,
        title=clean_title,
        description=description.strip() if description and description.strip() else None,
        due_on=due_on,
        max_score=max_score,
        filename=filename,
        content_type=content_type,
        size_bytes=len(content) if content is not None else None,
        content=content,
    )
    _create(db, assignment)
    return _assignment_out(assignment)


@router.get("/offerings/{offering_id}/assignments")
def list_offering_assignments(
    offering_id: int,
    user: User = Depends(require_roles("faculty")),
    db: Session = Depends(get_db),
):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    assignments = db.scalars(select(Assignment).where(
        Assignment.college_id == user.college_id,
        Assignment.offering_id == offering.id,
    ).order_by(Assignment.due_on, Assignment.id)).all()
    counts = dict(db.execute(
        select(AssignmentSubmission.assignment_id, func.count(AssignmentSubmission.id))
        .where(AssignmentSubmission.assignment_id.in_([row.id for row in assignments]))
        .group_by(AssignmentSubmission.assignment_id)
    ).all()) if assignments else {}
    return [{**_assignment_out(row), "submission_count": counts.get(row.id, 0)} for row in assignments]


@router.get("/me/assignments")
def my_assignments(user: User = Depends(require_roles("student")), db: Session = Depends(get_db)):
    rows = db.execute(
        select(Assignment, CourseOffering, Course, AcademicTerm, AssignmentSubmission)
        .join(CourseOffering, Assignment.offering_id == CourseOffering.id)
        .join(Course, CourseOffering.course_id == Course.id)
        .join(AcademicTerm, CourseOffering.term_id == AcademicTerm.id)
        .join(Enrollment, Enrollment.offering_id == CourseOffering.id)
        .outerjoin(AssignmentSubmission, (AssignmentSubmission.assignment_id == Assignment.id) &
                   (AssignmentSubmission.enrollment_id == Enrollment.id))
        .where(Assignment.college_id == user.college_id, Enrollment.student_id == user.id,
               Enrollment.status == "enrolled")
        .order_by(Assignment.due_on, Assignment.id.desc())
    ).all()
    result = []
    for assignment, offering, course, term, submission in rows:
        result.append({
            **_assignment_out(assignment),
            "course_code": course.code,
            "course_title": course.title,
            "term_name": term.name,
            "submission": None if submission is None else {
                "id": submission.id,
                "filename": submission.filename,
                "submitted_at": submission.submitted_at,
            },
        })
    return result


@router.post("/assignments/{assignment_id}/submissions", status_code=201)
async def submit_assignment(
    assignment_id: int,
    file: UploadFile = File(),
    user: User = Depends(require_roles("student")),
    db: Session = Depends(get_db),
):
    assignment = require_college_record(db.get(Assignment, assignment_id), user)
    _, enrollment = _require_assignment_access(db, assignment, user)
    if assignment.due_on and assignment.due_on < date.today():
        raise HTTPException(status_code=422, detail="The assignment deadline has passed")
    content, filename, content_type = await _read_assignment_file(file)
    submission = db.scalar(select(AssignmentSubmission).where(
        AssignmentSubmission.assignment_id == assignment.id,
        AssignmentSubmission.enrollment_id == enrollment.id,
    ))
    if submission is None:
        submission = AssignmentSubmission(
            college_id=user.college_id,
            assignment_id=assignment.id,
            enrollment_id=enrollment.id,
            filename=filename,
            content_type=content_type,
            size_bytes=len(content),
            content=content,
        )
        db.add(submission)
    else:
        submission.filename = filename
        submission.content_type = content_type
        submission.size_bytes = len(content)
        submission.content = content
        submission.submitted_at = datetime.now(UTC)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=409, detail="Submission changed concurrently; retry") from None
    db.refresh(submission)
    return {"id": submission.id, "filename": submission.filename, "submitted_at": submission.submitted_at}


@router.get("/assignments/{assignment_id}/submissions")
def list_assignment_submissions(
    assignment_id: int,
    user: User = Depends(require_roles("faculty")),
    db: Session = Depends(get_db),
):
    assignment = require_college_record(db.get(Assignment, assignment_id), user)
    _require_assignment_access(db, assignment, user)
    rows = db.execute(select(AssignmentSubmission, Enrollment, User).join(
        Enrollment, AssignmentSubmission.enrollment_id == Enrollment.id,
    ).join(User, Enrollment.student_id == User.id).where(
        AssignmentSubmission.assignment_id == assignment.id,
        AssignmentSubmission.college_id == user.college_id,
    ).order_by(User.full_name)).all()
    return [{"id": item.id, "student_name": student.full_name, "student_number": student.student_number,
             "filename": item.filename, "size_bytes": item.size_bytes, "submitted_at": item.submitted_at}
            for item, _, student in rows]


@router.get("/assignments/{assignment_id}/download")
def download_assignment(assignment_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    assignment = require_college_record(db.get(Assignment, assignment_id), user)
    _require_assignment_access(db, assignment, user)
    if assignment.content is None or assignment.filename is None:
        raise HTTPException(status_code=404, detail="This assignment has no attached file")
    return _download_response(assignment.content, assignment.content_type, assignment.filename)


@router.get("/assignment-submissions/{submission_id}/download")
def download_assignment_submission(
    submission_id: int,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    submission = require_college_record(db.get(AssignmentSubmission, submission_id), user)
    assignment = require_college_record(db.get(Assignment, submission.assignment_id), user)
    offering, enrollment = _require_assignment_access(db, assignment, user)
    if user.role == "student" and enrollment.id != submission.enrollment_id:
        raise HTTPException(status_code=403, detail="Submission belongs to another student")
    return _download_response(submission.content, submission.content_type, submission.filename)


@router.post("/offerings/{offering_id}/materials", status_code=201)
async def upload_course_material(
    offering_id: int,
    title: str = Form(min_length=2, max_length=200),
    description: str | None = Form(default=None, max_length=5000),
    file: UploadFile = File(),
    user: User = Depends(require_roles("faculty")),
    db: Session = Depends(get_db),
):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    filename = PurePosixPath((file.filename or "").replace("\\", "/")).name
    extension = PurePosixPath(filename).suffix.lower()
    if not filename or len(filename) > 255 or extension not in _MATERIAL_TYPES:
        raise HTTPException(status_code=422, detail="Upload a PDF, text, Word, or PowerPoint file")
    content = await file.read(_MATERIAL_MAX_BYTES + 1)
    if not content:
        raise HTTPException(status_code=422, detail="The file is empty")
    if len(content) > _MATERIAL_MAX_BYTES:
        raise HTTPException(status_code=413, detail="Files must be 20 MB or smaller")
    clean_title = title.strip()
    if len(clean_title) < 2:
        raise HTTPException(status_code=422, detail="Title must be at least 2 characters")
    material = CourseMaterial(
        college_id=user.college_id,
        offering_id=offering.id,
        uploaded_by=user.id,
        title=clean_title,
        description=description.strip() if description and description.strip() else None,
        filename=filename,
        content_type=_MATERIAL_TYPES[extension],
        size_bytes=len(content),
        content=content,
    )
    _create(db, material)
    return _material_out(material)


@router.get("/offerings/{offering_id}/materials")
def list_course_materials(
    offering_id: int,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    _require_material_access(db, offering, user)
    return [
        _material_out(material)
        for material in db.scalars(select(CourseMaterial).where(
            CourseMaterial.college_id == user.college_id,
            CourseMaterial.offering_id == offering.id,
        ).order_by(CourseMaterial.created_at.desc(), CourseMaterial.id.desc())).all()
    ]


@router.get("/materials/{material_id}/download")
def download_course_material(
    material_id: int,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    material = require_college_record(db.get(CourseMaterial, material_id), user)
    offering = require_college_record(db.get(CourseOffering, material.offering_id), user)
    _require_material_access(db, offering, user)
    safe_name = quote(material.filename, safe="")
    return Response(
        content=material.content,
        media_type=material.content_type,
        headers={"Content-Disposition": f"attachment; filename*=UTF-8''{safe_name}"},
    )


@router.post("/materials/{material_id}/learning-tools")
def generate_material_learning_tool(
    material_id: int,
    data: LearningToolIn,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    material = require_college_record(db.get(CourseMaterial, material_id), user)
    offering = require_college_record(db.get(CourseOffering, material.offering_id), user)
    _require_material_access(db, offering, user)
    if not settings.OPENROUTER_API_KEY:
        raise HTTPException(status_code=503, detail="Set OPENROUTER_API_KEY to use AI learning tools")
    try:
        source = extract_material_text(material.filename, material.content)
    except MaterialTextError as error:
        raise HTTPException(status_code=422, detail=str(error)) from None
    try:
        result = generate_learning_content(
            settings.OPENROUTER_API_KEY,
            settings.OPENROUTER_MODEL,
            data.tool,
            material.title,
            source,
        )
    except OpenAIError as error:
        logger.warning(
            "OpenRouter request failed: status=%s request_id=%s",
            getattr(error, "status_code", None),
            getattr(error, "request_id", None),
        )
        raise HTTPException(status_code=502, detail="AI could not generate study material") from None
    except LearningOutputError as error:
        logger.warning("OpenRouter returned no structured output: %s", error)
        raise HTTPException(status_code=502, detail="AI could not generate study material") from None
    except ValueError as error:
        details = error.errors(include_input=False) if hasattr(error, "errors") else type(error).__name__
        logger.warning("OpenRouter returned invalid structured output: %s", details)
        raise HTTPException(status_code=502, detail="AI could not generate study material") from None
    return {"tool": data.tool, **result}


@router.post("/offerings/{offering_id}/tutor")
def ask_course_tutor(
    offering_id: int,
    data: TutorQuestionIn,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    _require_material_access(db, offering, user)
    if not settings.OPENROUTER_API_KEY:
        raise HTTPException(status_code=503, detail="Set OPENROUTER_API_KEY to use the course tutor")

    materials = db.scalars(select(CourseMaterial).where(
        CourseMaterial.college_id == user.college_id,
        CourseMaterial.offering_id == offering.id,
    ).order_by(CourseMaterial.id)).all()

    contexts = []
    for material in materials:
        chunks = db.scalars(select(MaterialChunk).where(
            MaterialChunk.material_id == material.id,
        ).order_by(MaterialChunk.chunk_index)).all()
        if not chunks:
            try:
                source = extract_material_text(material.filename, material.content)
            except MaterialTextError:
                continue
            db.add_all(
                MaterialChunk(material_id=material.id, chunk_index=index, content=content)
                for index, content in enumerate(split_material_chunks(source))
            )
            try:
                db.commit()
            except IntegrityError:
                db.rollback()
            chunks = db.scalars(select(MaterialChunk).where(
                MaterialChunk.material_id == material.id,
            ).order_by(MaterialChunk.chunk_index)).all()
        contexts.extend({
            "id": chunk.id,
            "title": material.title,
            "filename": material.filename,
            "chunk_index": chunk.chunk_index,
            "content": chunk.content,
        } for chunk in chunks)

    retrieved = retrieve_relevant_chunks(data.question, contexts)
    question = (
        "Previous conversation (context only):\n"
        + "\n".join(f"{turn.role}: {turn.content}" for turn in data.history[-8:])
        + "\n\nCurrent question: "
        + data.question.strip()
        if data.history
        else data.question.strip()
    )
    try:
        if retrieved:
            try:
                result = generate_tutor_answer(
                    settings.OPENROUTER_API_KEY,
                    settings.OPENROUTER_MODEL,
                    question,
                    retrieved,
                )
            except LearningOutputError as error:
                logger.warning("OpenRouter course tutor returned unusable output; trying web search: %s", error)
            else:
                by_id = {chunk["id"]: chunk for chunk in retrieved}
                course_sources = [
                    by_id[source_id]
                    for source_id in dict.fromkeys(result["citation_ids"])
                    if source_id in by_id
                ] if result["answerable"] else []
                if result["answerable"] and course_sources:
                    return {
                        "answer": result["answer"],
                        "sources": [
                            {"type": "course", "title": source["title"],
                             "filename": source["filename"],
                             "chunk": source["chunk_index"] + 1,
                             "excerpt": source["content"]}
                            for source in course_sources
                        ],
                    }

        result = generate_tutor_answer(
            settings.OPENROUTER_API_KEY,
            settings.OPENROUTER_MODEL,
            question,
            retrieved,
            web_search=True,
        )
    except OpenAIError as error:
        logger.warning(
            "OpenRouter tutor request failed: status=%s request_id=%s",
            getattr(error, "status_code", None),
            getattr(error, "request_id", None),
        )
        raise HTTPException(status_code=502, detail="The course tutor could not answer right now") from None
    except (LearningOutputError, ValueError) as error:
        details = error.errors(include_input=False) if hasattr(error, "errors") else type(error).__name__
        details = str(error) if isinstance(error, LearningOutputError) else details
        logger.warning("OpenRouter tutor returned invalid structured output: %s", details)
        raise HTTPException(status_code=502, detail="The course tutor could not produce a cited answer") from None

    web_sources = result.get("web_sources", []) if result["answerable"] else []
    if not web_sources:
        return {
            "answer": "I couldn't find a supported answer in the course materials or reliable web sources. Try asking in a different way.",
            "sources": [],
        }
    return {
        "answer": result["answer"],
        "sources": [
            {"type": "web", **source} for source in web_sources
        ],
    }


@router.get("/offerings/{offering_id}/attendance")
def list_offering_attendance(
    offering_id: int,
    attended_on: date,
    user: User = Depends(require_roles("faculty")),
    db: Session = Depends(get_db),
):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    _require_scheduled_attendance_day(db, offering, attended_on, user)
    rows = db.execute(
        select(Attendance.enrollment_id, Attendance.status).join(
            Enrollment, Attendance.enrollment_id == Enrollment.id,
        ).where(
            Attendance.college_id == user.college_id,
            Attendance.attended_on == attended_on,
            Enrollment.offering_id == offering.id,
            Enrollment.status == "enrolled",
        ).order_by(Attendance.enrollment_id)
    ).all()
    return [
        {"enrollment_id": enrollment_id, "status": status}
        for enrollment_id, status in rows
    ]


@router.get("/assessments/{assessment_id}/grades", response_model=list[GradeOut])
def list_assessment_grades(
    assessment_id: int,
    user: User = Depends(require_roles("faculty")),
    db: Session = Depends(get_db),
):
    assessment = require_college_record(db.get(Assessment, assessment_id), user)
    offering = require_college_record(db.get(CourseOffering, assessment.offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    return db.scalars(select(Grade).where(
        Grade.college_id == user.college_id,
        Grade.assessment_id == assessment.id,
    ).order_by(Grade.enrollment_id)).all()


@router.post("/assessments/{assessment_id}/grades", response_model=GradeOut, status_code=201)
def record_grade(assessment_id: int, data: GradeIn, user: User = Depends(require_roles("faculty")), db: Session = Depends(get_db)):
    assessment = require_college_record(db.get(Assessment, assessment_id), user)
    offering = require_college_record(db.get(CourseOffering, assessment.offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    if data.score > assessment.max_score:
        raise HTTPException(status_code=422, detail="Score cannot exceed the assessment maximum")
    enrollment = require_college_record(db.get(Enrollment, data.enrollment_id), user)
    if enrollment.status != "enrolled":
        raise HTTPException(status_code=422, detail="Student is not actively enrolled in this offering")
    if enrollment.offering_id != offering.id:
        raise HTTPException(status_code=422, detail="Enrollment is not in this offering")
    grade = db.scalar(select(Grade).where(
        Grade.assessment_id == assessment_id, Grade.enrollment_id == enrollment.id,
    ))
    if grade is not None:
        grade.score = data.score
        db.commit()
        db.refresh(grade)
        return grade
    return _create(db, Grade(college_id=user.college_id, assessment_id=assessment_id, **data.model_dump()))


@router.post("/offerings/{offering_id}/attendance", status_code=201)
def record_attendance(offering_id: int, data: AttendanceIn, user: User = Depends(require_roles("faculty")), db: Session = Depends(get_db)):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    _require_scheduled_attendance_day(db, offering, data.attended_on, user)
    enrollment = require_college_record(db.get(Enrollment, data.enrollment_id), user)
    if enrollment.status != "enrolled":
        raise HTTPException(status_code=422, detail="Student is not actively enrolled in this offering")
    if enrollment.offering_id != offering.id:
        raise HTTPException(status_code=422, detail="Enrollment is not in this offering")
    attendance = db.scalar(select(Attendance).where(
        Attendance.enrollment_id == enrollment.id, Attendance.attended_on == data.attended_on,
    ))
    if attendance is not None:
        attendance.status = data.status
        db.commit()
        db.refresh(attendance)
        return attendance
    return _create(db, Attendance(college_id=user.college_id, **data.model_dump()))


@router.post("/offerings/{offering_id}/attendance/qr", response_model=AttendanceQrOut)
def create_attendance_qr(
    offering_id: int,
    data: AttendanceQrCreateIn,
    user: User = Depends(require_roles("faculty")),
    db: Session = Depends(get_db),
):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    session = db.scalar(select(CourseSession).where(
        CourseSession.college_id == user.college_id,
        CourseSession.offering_id == offering.id,
        CourseSession.weekday == data.attended_on.isoweekday(),
    ).order_by(CourseSession.starts_at))
    if session is None:
        raise HTTPException(status_code=422, detail="No class is scheduled for this date")
    expires_at = datetime.now(UTC) + timedelta(seconds=8)
    token = jwt.encode(
        {
            "type": "attendance_qr",
            "offering_id": offering.id,
            "session_id": session.id,
            "college_id": user.college_id,
            "attended_on": data.attended_on.isoformat(),
            "exp": expires_at,
        },
        settings.JWT_SECRET,
        algorithm="HS256",
    )
    return {"token": token, "expires_at": expires_at}


@router.post("/attendance/check-in")
def check_in_with_attendance_qr(
    data: AttendanceCheckInIn,
    user: User = Depends(require_roles("student")),
    db: Session = Depends(get_db),
):
    try:
        claims = jwt.decode(data.token, settings.JWT_SECRET, algorithms=["HS256"])
        offering_id = int(claims["offering_id"])
        session_id = int(claims["session_id"])
        attended_on = date.fromisoformat(claims["attended_on"])
        if claims.get("type") != "attendance_qr" or claims.get("college_id") != user.college_id:
            raise ValueError
    except (jwt.InvalidTokenError, KeyError, TypeError, ValueError):
        raise HTTPException(status_code=400, detail="QR code is invalid or expired") from None

    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    session = db.scalar(select(CourseSession).where(
        CourseSession.id == session_id,
        CourseSession.college_id == user.college_id,
        CourseSession.offering_id == offering.id,
        CourseSession.weekday == attended_on.isoweekday(),
    ))
    if session is None:
        raise HTTPException(status_code=400, detail="QR code is invalid or expired")
    enrollment = db.scalar(select(Enrollment).where(
        Enrollment.college_id == user.college_id,
        Enrollment.offering_id == offering.id,
        Enrollment.student_id == user.id,
        Enrollment.status == "enrolled",
    ))
    if enrollment is None:
        raise HTTPException(status_code=403, detail="You are not actively enrolled in this offering")

    attendance = db.scalar(select(Attendance).where(
        Attendance.college_id == user.college_id,
        Attendance.enrollment_id == enrollment.id,
        Attendance.attended_on == attended_on,
    ))
    if attendance is not None:
        if attendance.status != "present":
            raise HTTPException(status_code=409, detail="Attendance is already recorded; contact your faculty member")
        return {"attended_on": attendance.attended_on, "status": attendance.status}

    attendance = Attendance(
        college_id=user.college_id,
        enrollment_id=enrollment.id,
        attended_on=attended_on,
        status="present",
    )
    db.add(attendance)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        attendance = db.scalar(select(Attendance).where(
            Attendance.college_id == user.college_id,
            Attendance.enrollment_id == enrollment.id,
            Attendance.attended_on == attended_on,
        ))
        if attendance is None or attendance.status != "present":
            raise HTTPException(status_code=409, detail="Attendance was recorded concurrently; contact your faculty member") from None
    else:
        db.refresh(attendance)
    return {"attended_on": attendance.attended_on, "status": attendance.status}


@router.post("/offerings/{offering_id}/attendance/batch")
def record_attendance_batch(
    offering_id: int,
    data: AttendanceBatchIn,
    user: User = Depends(require_roles("faculty")),
    db: Session = Depends(get_db),
):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    _require_scheduled_attendance_day(db, offering, data.attended_on, user)

    enrollment_ids = [mark.enrollment_id for mark in data.marks]
    enrollments = db.scalars(select(Enrollment).where(
        Enrollment.id.in_(enrollment_ids),
        Enrollment.college_id == user.college_id,
        Enrollment.offering_id == offering.id,
        Enrollment.status == "enrolled",
    )).all()
    if len(enrollments) != len(enrollment_ids):
        raise HTTPException(status_code=422, detail="Every mark must belong to an active enrollment in this offering")

    existing = {
        row.enrollment_id: row
        for row in db.scalars(select(Attendance).where(
            Attendance.college_id == user.college_id,
            Attendance.attended_on == data.attended_on,
            Attendance.enrollment_id.in_(enrollment_ids),
        )).all()
    }
    for mark in data.marks:
        row = existing.get(mark.enrollment_id)
        if row is None:
            row = Attendance(
                college_id=user.college_id,
                enrollment_id=mark.enrollment_id,
                attended_on=data.attended_on,
                status=mark.status,
            )
            db.add(row)
            existing[mark.enrollment_id] = row
        else:
            row.status = mark.status
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=409, detail="Attendance changed concurrently; reload and retry") from None
    saved = []
    for enrollment_id in enrollment_ids:
        row = existing[enrollment_id]
        db.refresh(row)
        saved.append({
            "enrollment_id": row.enrollment_id,
            "attended_on": row.attended_on,
            "status": row.status,
        })
    return saved


@router.get("/health")
def health():
    return {"status": "ok"}


def _create(db: Session, record):
    db.add(record)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=409, detail="A record with these values already exists") from None
    db.refresh(record)
    return record


def _offering_out(offering: CourseOffering, course: Course, term: AcademicTerm) -> dict:
    return {"id": offering.id, "course_id": offering.course_id, "term_id": offering.term_id,
            "faculty_id": offering.faculty_id, "section": offering.section, "room": offering.room,
            "capacity": offering.capacity, "course_code": course.code, "course_title": course.title,
            "term_name": term.name}


def _assignment_out(assignment: Assignment) -> dict:
    return {
        "id": assignment.id,
        "offering_id": assignment.offering_id,
        "title": assignment.title,
        "description": assignment.description,
        "due_on": assignment.due_on,
        "max_score": assignment.max_score,
        "filename": assignment.filename,
        "content_type": assignment.content_type,
        "size_bytes": assignment.size_bytes,
        "created_at": assignment.created_at,
    }


def _require_assignment_access(
    db: Session, assignment: Assignment, user: User,
) -> tuple[CourseOffering, Enrollment | None]:
    offering = require_college_record(db.get(CourseOffering, assignment.offering_id), user)
    if user.role == "faculty" and offering.faculty_id == user.id:
        return offering, None
    if user.role == "student":
        enrollment = db.scalar(select(Enrollment).where(
            Enrollment.college_id == user.college_id,
            Enrollment.offering_id == offering.id,
            Enrollment.student_id == user.id,
            Enrollment.status == "enrolled",
        ))
        if enrollment is not None:
            return offering, enrollment
    raise HTTPException(status_code=403, detail="Assignment access is restricted")


async def _read_assignment_file(file: UploadFile) -> tuple[bytes, str, str]:
    filename = PurePosixPath((file.filename or "").replace("\\", "/")).name
    extension = PurePosixPath(filename).suffix.lower()
    if not filename or len(filename) > 255 or extension not in _ASSIGNMENT_TYPES:
        raise HTTPException(status_code=422, detail="Use a PDF, text, Word, PowerPoint, ZIP, or image file")
    content = await file.read(_MATERIAL_MAX_BYTES + 1)
    if not content:
        raise HTTPException(status_code=422, detail="The file is empty")
    if len(content) > _MATERIAL_MAX_BYTES:
        raise HTTPException(status_code=413, detail="Files must be 20 MB or smaller")
    return content, filename, _ASSIGNMENT_TYPES[extension]


def _download_response(content: bytes, content_type: str | None, filename: str) -> Response:
    safe_name = quote(filename, safe="")
    return Response(
        content=content,
        media_type=content_type or "application/octet-stream",
        headers={"Content-Disposition": f"attachment; filename*=UTF-8''{safe_name}"},
    )


def _require_scheduled_attendance_day(
    db: Session, offering: CourseOffering, attended_on: date, user: User,
) -> None:
    session = db.scalar(select(CourseSession.id).where(
        CourseSession.college_id == user.college_id,
        CourseSession.offering_id == offering.id,
        CourseSession.weekday == attended_on.isoweekday(),
    ).limit(1))
    if session is None:
        raise HTTPException(status_code=422, detail="No class is scheduled for this date")


def _require_material_access(db: Session, offering: CourseOffering, user: User) -> None:
    if user.role == "faculty" and offering.faculty_id == user.id:
        return
    if user.role == "student" and db.scalar(select(Enrollment.id).where(
        Enrollment.college_id == user.college_id,
        Enrollment.offering_id == offering.id,
        Enrollment.student_id == user.id,
        Enrollment.status == "enrolled",
    )) is not None:
        return
    raise HTTPException(status_code=403, detail="Course material access is restricted")


def _material_out(material: CourseMaterial) -> dict:
    return {
        "id": material.id,
        "offering_id": material.offering_id,
        "title": material.title,
        "description": material.description,
        "filename": material.filename,
        "content_type": material.content_type,
        "size_bytes": material.size_bytes,
        "created_at": material.created_at,
    }
