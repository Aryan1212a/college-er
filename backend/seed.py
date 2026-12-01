#!/usr/bin/env python3
"""Idempotently create a demo college, catalog, roles, and enrollments."""

from datetime import date, time
from decimal import Decimal

from sqlalchemy import select

from app.core.config import settings
from app.core.passwords import hash_password
from app.db.session import SessionLocal
from app.models import AcademicTerm, Assessment, College, Course, CourseOffering, CourseSession, Department, Enrollment, FeeInvoice, Grade, Notice, Program, ProgramEnrollment, User


def seed() -> None:
    with SessionLocal.begin() as db:
        college = db.scalar(select(College).where(College.code == "DEMO"))
        if college is None:
            college = College(name=settings.COLLEGE_NAME, code="DEMO")
            db.add(college)
            db.flush()

        def one_or_create(model, filters: dict, values: dict):
            row = db.scalar(select(model).filter_by(**filters))
            if row is None:
                row = model(**values)
                db.add(row)
                db.flush()
            return row

        cs = one_or_create(Department, {"college_id": college.id, "code": "CS"},
                           {"college_id": college.id, "code": "CS", "name": "Computer Science"})
        biz = one_or_create(Department, {"college_id": college.id, "code": "BUS"},
                            {"college_id": college.id, "code": "BUS", "name": "Business"})
        bscs = one_or_create(Program, {"college_id": college.id, "code": "BSCS"},
                             {"college_id": college.id, "department_id": cs.id, "code": "BSCS", "name": "BSc Computer Science", "duration_years": 4})
        one_or_create(Program, {"college_id": college.id, "code": "BBA"},
                      {"college_id": college.id, "department_id": biz.id, "code": "BBA", "name": "Bachelor of Business Administration", "duration_years": 3})

        programming = one_or_create(Course, {"college_id": college.id, "code": "CS101"},
                                    {"college_id": college.id, "department_id": cs.id, "code": "CS101", "title": "Programming Fundamentals", "credits": Decimal("4.0")})
        databases = one_or_create(Course, {"college_id": college.id, "code": "CS202"},
                                  {"college_id": college.id, "department_id": cs.id, "code": "CS202", "title": "Database Systems", "credits": Decimal("3.0")})
        term_name = f"Fall {date.today().year}"
        term = one_or_create(AcademicTerm, {"college_id": college.id, "name": term_name},
                             {"college_id": college.id, "name": term_name, "starts_on": date(date.today().year, 8, 1), "ends_on": date(date.today().year, 12, 20)})

        admin = one_or_create(User, {"college_id": college.id, "email": settings.SEED_ADMIN_EMAIL},
                              {"college_id": college.id, "email": settings.SEED_ADMIN_EMAIL, "full_name": "College Administrator", "password_hash": hash_password(settings.SEED_ADMIN_PASSWORD), "role": "admin"})
        faculty = one_or_create(User, {"college_id": college.id, "email": "faculty@college.edu"},
                                {"college_id": college.id, "email": "faculty@college.edu", "full_name": "Dr. Asha Rao", "password_hash": hash_password(settings.SEED_DEMO_PASSWORD), "role": "faculty"})
        student = one_or_create(User, {"college_id": college.id, "email": "student@college.edu"},
                                {"college_id": college.id, "email": "student@college.edu", "full_name": "Aarav Sharma", "password_hash": hash_password(settings.SEED_DEMO_PASSWORD), "role": "student", "student_number": "DEMO-2026-001"})
        student.erp_id = student.erp_id or "ERP2026-001"
        student.admission_number = student.admission_number or "ADM-2026-001"
        student.roll_number = student.roll_number or "CS-2026-001"
        registrar = one_or_create(User, {"college_id": college.id, "email": "registrar@college.edu"},
                                  {"college_id": college.id, "email": "registrar@college.edu", "full_name": "College Registrar", "password_hash": hash_password(settings.SEED_DEMO_PASSWORD), "role": "registrar"})
        one_or_create(ProgramEnrollment, {"college_id": college.id, "program_id": bscs.id, "student_id": student.id},
                      {"college_id": college.id, "program_id": bscs.id, "student_id": student.id, "started_on": date(date.today().year, 8, 1)})

        for course, section in ((programming, "A"), (databases, "A")):
            offering = one_or_create(CourseOffering, {"course_id": course.id, "term_id": term.id, "section": section},
                                     {"college_id": college.id, "course_id": course.id, "term_id": term.id, "faculty_id": faculty.id, "section": section, "room": "Engineering 201", "capacity": 40})
            enrollment = one_or_create(Enrollment, {"offering_id": offering.id, "student_id": student.id},
                                       {"college_id": college.id, "offering_id": offering.id, "student_id": student.id})
            one_or_create(CourseSession, {"offering_id": offering.id, "weekday": 2},
                          {"college_id": college.id, "offering_id": offering.id, "weekday": 2, "starts_at": time(10, 0), "ends_at": time(11, 30), "room": "Engineering 201"})
            assessment = one_or_create(Assessment, {"offering_id": offering.id, "title": "Midterm"},
                                       {"college_id": college.id, "offering_id": offering.id, "title": "Midterm", "max_score": Decimal("100")})
            one_or_create(Grade, {"assessment_id": assessment.id, "enrollment_id": enrollment.id},
                          {"college_id": college.id, "assessment_id": assessment.id, "enrollment_id": enrollment.id, "score": Decimal("86")})

        one_or_create(FeeInvoice, {"college_id": college.id, "student_id": student.id, "term_id": term.id, "description": "Tuition"},
                      {"college_id": college.id, "student_id": student.id, "term_id": term.id, "description": "Tuition", "amount": Decimal("1250.00"), "due_on": date(date.today().year, 9, 30)})
        one_or_create(Notice, {"college_id": college.id, "title": "Welcome to the semester"},
                      {"college_id": college.id, "author_id": admin.id, "title": "Welcome to the semester", "body": "The academic term is underway.", "audience": "all"})

    print(f"Seeded {settings.COLLEGE_NAME}; admin login: {settings.SEED_ADMIN_EMAIL}")
    print(f"Faculty/student/registrar demo password: {settings.SEED_DEMO_PASSWORD}")


if __name__ == "__main__":
    seed()
