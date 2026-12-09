from datetime import date, time
from decimal import Decimal

import pytest


@pytest.fixture
def faculty_records(records, test_database):
    from app.models import Assessment, Attendance, CourseSession, Enrollment, Grade

    with test_database() as db:
        enrollment = Enrollment(
            college_id=records["college_a"].id,
            offering_id=records["offering_a"].id,
            student_id=records["student_a"].id,
        )
        db.add(enrollment)
        db.flush()
        assessment = Assessment(
            college_id=records["college_a"].id,
            offering_id=records["offering_a"].id,
            title="Midterm",
            max_score=Decimal("100"),
        )
        db.add(assessment)
        db.flush()
        grade = Grade(
            college_id=records["college_a"].id,
            assessment_id=assessment.id,
            enrollment_id=enrollment.id,
            score=Decimal("82"),
        )
        attendance = Attendance(
            college_id=records["college_a"].id,
            enrollment_id=enrollment.id,
            attended_on=date(2026, 11, 22),
            status="present",
        )
        session = CourseSession(
            college_id=records["college_a"].id,
            offering_id=records["offering_a"].id,
            weekday=7,
            starts_at=time(9),
            ends_at=time(10),
        )
        db.add_all([grade, attendance, session])
        db.commit()
        return {
            "enrollment_id": enrollment.id,
            "assessment_id": assessment.id,
        }


def token(client, email, college_code="COLA"):
    response = client.post(
        "/api/v1/auth/login",
        json={
            "college_code": college_code,
            "email": email,
            "password": "correct-horse-battery",
        },
    )
    return response.json()["access_token"]


def headers(access_token):
    return {"Authorization": f"Bearer {access_token}"}


def test_assigned_faculty_can_load_attendance_for_offering_and_date(
    client, records, faculty_records
):
    response = client.get(
        f"/api/v1/offerings/{records['offering_a'].id}/attendance",
        params={"attended_on": "2026-11-22"},
        headers=headers(token(client, "faculty@a.example")),
    )

    assert response.status_code == 200
    assert response.json() == [
        {"enrollment_id": faculty_records["enrollment_id"], "status": "present"}
    ]


def test_assigned_faculty_can_load_saved_assessment_grades(
    client, records, faculty_records
):
    response = client.get(
        f"/api/v1/assessments/{faculty_records['assessment_id']}/grades",
        headers=headers(token(client, "faculty@a.example")),
    )

    assert response.status_code == 200
    assert response.json() == [
        {
            "assessment_id": faculty_records["assessment_id"],
            "enrollment_id": faculty_records["enrollment_id"],
            "score": "82.00",
        }
    ]


@pytest.mark.parametrize("email", ["admin@a.example", "student@a.example"])
def test_non_faculty_cannot_read_faculty_records(
    client, records, faculty_records, email
):
    access_token = token(client, email)

    attendance = client.get(
        f"/api/v1/offerings/{records['offering_a'].id}/attendance",
        params={"attended_on": "2026-11-22"},
        headers=headers(access_token),
    )
    grades = client.get(
        f"/api/v1/assessments/{faculty_records['assessment_id']}/grades",
        headers=headers(access_token),
    )

    assert attendance.status_code == 403
    assert grades.status_code == 403


def test_attendance_batch_validates_all_marks_before_changing_saved_records(
    client, records, faculty_records
):
    access_token = token(client, "faculty@a.example")
    path = f"/api/v1/offerings/{records['offering_a'].id}/attendance/batch"

    rejected = client.post(
        path,
        headers=headers(access_token),
        json={
            "attended_on": "2026-11-22",
            "marks": [
                {"enrollment_id": faculty_records["enrollment_id"], "status": "absent"},
                {"enrollment_id": 999999, "status": "present"},
            ],
        },
    )
    saved = client.get(
        f"/api/v1/offerings/{records['offering_a'].id}/attendance",
        params={"attended_on": "2026-11-22"},
        headers=headers(access_token),
    )

    assert rejected.status_code == 422
    assert saved.json() == [
        {"enrollment_id": faculty_records["enrollment_id"], "status": "present"}
    ]


def test_attendance_batch_updates_all_valid_marks(
    client, records, faculty_records
):
    response = client.post(
        f"/api/v1/offerings/{records['offering_a'].id}/attendance/batch",
        headers=headers(token(client, "faculty@a.example")),
        json={
            "attended_on": "2026-11-22",
            "marks": [
                {"enrollment_id": faculty_records["enrollment_id"], "status": "absent"}
            ],
        },
    )

    assert response.status_code == 200
    assert response.json() == [
        {
            "enrollment_id": faculty_records["enrollment_id"],
            "attended_on": "2026-11-22",
            "status": "absent",
        }
    ]


def test_offering_creation_requires_an_assigned_faculty(client, records):
    response = client.post(
        "/api/v1/offerings",
        headers=headers(token(client, "admin@a.example")),
        json={
            "course_id": records["offering_a"].course_id,
            "term_id": records["offering_a"].term_id,
            "section": "B",
        },
    )

    assert response.status_code == 422
