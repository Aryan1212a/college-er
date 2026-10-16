from datetime import date

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.api.deps import get_current_user, require_college_record, require_roles
from app.core.security import create_access_token, verify_password
from app.core.passwords import hash_password
from app.db.session import get_db
from app.models import (
    AcademicTerm, Assessment, Attendance, College, Course, CourseOffering, Department,
    CourseSession, Enrollment, FeeInvoice, Grade, Notice, Program, ProgramEnrollment, User,
)
from app.schemas import (
    AssessmentIn, AttendanceIn, CourseIn, CourseOut, DepartmentIn, DepartmentOut,
    EnrollmentIn, EnrollmentOut, GradeIn, GradeOut, LoginIn, OfferingIn,
    OfferingOut, ProgramIn, ProgramOut, SessionIn, SessionOut, TermIn, TermOut,
    TokenOut, UserCreate, UserOut, InvoiceIn, NoticeIn, ProgramEnrollmentIn, ProgramEnrollmentOut,
)

router = APIRouter(prefix="/api/v1")
manager = Depends(require_roles("admin", "registrar"))


@router.post("/auth/login", response_model=TokenOut)
def login(data: LoginIn, db: Session = Depends(get_db)):
    user = db.scalar(select(User).join(College).where(User.email == data.email, College.code == data.college_code))
    if user is None or not user.active or not verify_password(data.password, user.password_hash):
        raise HTTPException(status_code=401, detail="Invalid email or password")
    return TokenOut(access_token=create_access_token(user.id, user.role, user.college_id), user=user)


@router.get("/auth/me", response_model=UserOut)
def me(user: User = Depends(get_current_user)):
    return user


@router.get("/users", response_model=list[UserOut])
def list_users(user: User = manager, db: Session = Depends(get_db)):
    return db.scalars(select(User).where(User.college_id == user.college_id).order_by(User.full_name)).all()


@router.post("/users", response_model=UserOut, status_code=201)
def create_user(data: UserCreate, user: User = manager, db: Session = Depends(get_db)):
    if data.role == "student" and not data.student_number:
        raise HTTPException(status_code=422, detail="Student number is required for students")
    return _create(db, User(college_id=user.college_id, email=data.email, full_name=data.full_name,
                            password_hash=hash_password(data.password), role=data.role,
                            student_number=data.student_number))


@router.get("/departments", response_model=list[DepartmentOut])
def list_departments(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    return db.scalars(select(Department).where(Department.college_id == user.college_id).order_by(Department.name)).all()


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
    if data.faculty_id is not None:
        faculty = require_college_record(db.get(User, data.faculty_id), user)
        if faculty.role != "faculty":
            raise HTTPException(status_code=422, detail="Assigned user must have the faculty role")
    offering = _create(db, CourseOffering(college_id=user.college_id, **data.model_dump()))
    return _offering_out(offering, db.get(Course, offering.course_id), db.get(AcademicTerm, offering.term_id))


@router.post("/enrollments", response_model=EnrollmentOut, status_code=201)
def enroll_student(data: EnrollmentIn, user: User = manager, db: Session = Depends(get_db)):
    offering = require_college_record(db.scalar(select(CourseOffering).where(
        CourseOffering.id == data.offering_id, CourseOffering.college_id == user.college_id,
    ).with_for_update()), user)
    student = require_college_record(db.get(User, data.student_id), user)
    if student.role != "student":
        raise HTTPException(status_code=422, detail="Enrollment requires a student account")
    current = db.query(Enrollment).filter_by(offering_id=offering.id, status="enrolled").count()
    if current >= offering.capacity:
        raise HTTPException(status_code=409, detail="Course offering is full")
    return _create(db, Enrollment(college_id=user.college_id, **data.model_dump()))


@router.get("/offerings/{offering_id}/sessions", response_model=list[SessionOut])
def list_sessions(offering_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if user.role == "faculty" and offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    if user.role == "student" and db.scalar(select(Enrollment.id).where(Enrollment.offering_id == offering.id, Enrollment.student_id == user.id)) is None:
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
    return _create(db, CourseSession(college_id=user.college_id, offering_id=offering.id, **data.model_dump()))


@router.get("/me/grades", response_model=list[GradeOut])
def my_grades(user: User = Depends(require_roles("student")), db: Session = Depends(get_db)):
    return db.scalars(select(Grade).join(Enrollment).where(Enrollment.student_id == user.id, Grade.college_id == user.college_id)).all()


@router.get("/me/attendance")
def my_attendance(user: User = Depends(require_roles("student")), db: Session = Depends(get_db)):
    rows = db.scalars(select(Attendance).join(Enrollment).where(Enrollment.student_id == user.id, Attendance.college_id == user.college_id).order_by(Attendance.attended_on.desc())).all()
    return [{"id": row.id, "enrollment_id": row.enrollment_id, "attended_on": row.attended_on, "status": row.status} for row in rows]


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
    return _create(db, Grade(college_id=user.college_id, assessment_id=assessment_id, **data.model_dump()))


@router.post("/offerings/{offering_id}/attendance", status_code=201)
def record_attendance(offering_id: int, data: AttendanceIn, user: User = Depends(require_roles("faculty")), db: Session = Depends(get_db)):
    offering = require_college_record(db.get(CourseOffering, offering_id), user)
    if offering.faculty_id != user.id:
        raise HTTPException(status_code=403, detail="Offering is not assigned to you")
    enrollment = require_college_record(db.get(Enrollment, data.enrollment_id), user)
    if enrollment.status != "enrolled":
        raise HTTPException(status_code=422, detail="Student is not actively enrolled in this offering")
    if enrollment.offering_id != offering.id:
        raise HTTPException(status_code=422, detail="Enrollment is not in this offering")
    return _create(db, Attendance(college_id=user.college_id, **data.model_dump()))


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
