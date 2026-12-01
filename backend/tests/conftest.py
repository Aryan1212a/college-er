import os
import asyncio
from datetime import date

# Pin application imports to a test-only database before app.db.session is initialized.
TEST_DATABASE_URL = "sqlite+pysqlite:///:memory:"
os.environ["APP_ENV"] = "test"
os.environ["DATABASE_URL"] = TEST_DATABASE_URL
os.environ["JWT_SECRET"] = "test-only-signing-secret-not-for-deployments"

import pytest
import httpx
from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.db.session import Base, engine as configured_engine, get_db
from app.main import app


class InProcessClient:
    """Synchronous test helper that sends ASGI requests without opening sockets."""

    def request(self, method, path, **kwargs):
        async def send():
            transport = httpx.ASGITransport(app=app)
            async with httpx.AsyncClient(transport=transport, base_url="http://testserver") as client:
                return await client.request(method, path, **kwargs)

        return asyncio.run(send())

    def get(self, path, **kwargs):
        return self.request("GET", path, **kwargs)

    def post(self, path, **kwargs):
        return self.request("POST", path, **kwargs)

    def patch(self, path, **kwargs):
        return self.request("PATCH", path, **kwargs)


@pytest.fixture
def test_database():
    assert os.environ["DATABASE_URL"] == TEST_DATABASE_URL
    assert configured_engine.dialect.name == "sqlite", "Tests must never use the development database"
    engine = create_engine(
        TEST_DATABASE_URL,
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )

    @event.listens_for(engine, "connect")
    def enable_foreign_keys(connection, _record):
        connection.execute("PRAGMA foreign_keys=ON")

    Base.metadata.create_all(engine)
    factory = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)
    yield factory
    Base.metadata.drop_all(engine)
    engine.dispose()


@pytest.fixture
def client(test_database):
    def override_get_db():
        with test_database() as session:
            yield session

    app.dependency_overrides[get_db] = override_get_db
    try:
        yield InProcessClient()
    finally:
        app.dependency_overrides.clear()


@pytest.fixture
def records(test_database):
    from app.core.passwords import hash_password
    from app.models import (
        AcademicTerm,
        College,
        Course,
        CourseOffering,
        Department,
        User,
    )

    password_hash = hash_password("correct-horse-battery")
    with test_database() as db:
        college_a = College(name="College A", code="COLA")
        college_b = College(name="College B", code="COLB")
        db.add_all([college_a, college_b])
        db.flush()

        admin_a = User(
            college_id=college_a.id,
            email="admin@a.example",
            full_name="Admin A",
            password_hash=password_hash,
            role="admin",
        )
        student_a = User(
            college_id=college_a.id,
            email="student@a.example",
            full_name="Student A",
            password_hash=password_hash,
            role="student",
            student_number="A-001",
        )
        student_b = User(
            college_id=college_b.id,
            email="student@b.example",
            full_name="Student B",
            password_hash=password_hash,
            role="student",
            student_number="B-001",
        )
        faculty_a = User(
            college_id=college_a.id,
            email="faculty@a.example",
            full_name="Faculty A",
            password_hash=password_hash,
            role="faculty",
        )
        db.add_all([admin_a, student_a, student_b, faculty_a])
        db.flush()

        department_a = Department(college_id=college_a.id, code="CS", name="Computer Science")
        department_b = Department(college_id=college_b.id, code="CS", name="Computer Science")
        term_a = AcademicTerm(
            college_id=college_a.id,
            name="Fall A",
            starts_on=date(2026, 8, 1),
            ends_on=date(2026, 12, 20),
        )
        term_b = AcademicTerm(
            college_id=college_b.id,
            name="Fall B",
            starts_on=date(2026, 8, 1),
            ends_on=date(2026, 12, 20),
        )
        db.add_all([department_a, department_b, term_a, term_b])
        db.flush()
        course_a = Course(
            college_id=college_a.id,
            department_id=department_a.id,
            code="A101",
            title="Course A",
            credits=3,
        )
        course_b = Course(
            college_id=college_b.id,
            department_id=department_b.id,
            code="B101",
            title="Course B",
            credits=3,
        )
        db.add_all([course_a, course_b])
        db.flush()
        offering_a = CourseOffering(
            college_id=college_a.id,
            course_id=course_a.id,
            term_id=term_a.id,
            faculty_id=faculty_a.id,
            section="A",
        )
        offering_b = CourseOffering(
            college_id=college_b.id,
            course_id=course_b.id,
            term_id=term_b.id,
            section="A",
        )
        db.add_all([offering_a, offering_b])
        db.commit()
        return {
            "college_a": college_a,
            "college_b": college_b,
            "admin_a": admin_a,
            "student_a": student_a,
            "student_b": student_b,
            "faculty_a": faculty_a,
            "offering_a": offering_a,
            "offering_b": offering_b,
            "password": "correct-horse-battery",
        }
