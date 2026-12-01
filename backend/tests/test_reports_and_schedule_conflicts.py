from datetime import time

from app.models import CourseSession


def _token(client):
    response = client.post("/api/v1/auth/login", json={
        "college_code": "COLA", "email": "admin@a.example",
        "password": "correct-horse-battery",
    })
    return response.json()["access_token"]


def test_attendance_csv_is_tenant_scoped(client, records, faculty_records):
    response = client.get("/api/v1/reports/attendance.csv", headers={
        "Authorization": f"Bearer {_token(client)}",
    })

    assert response.status_code == 200
    assert response.headers["content-type"].startswith("text/csv")
    assert "Student A" in response.text
    assert "Student B" not in response.text


def test_overlapping_session_for_same_offering_is_rejected(client, records, test_database):
    with test_database() as db:
        db.add(CourseSession(
            college_id=records["college_a"].id,
            offering_id=records["offering_a"].id,
            weekday=1, starts_at=time(9), ends_at=time(10), room="R1",
        ))
        db.commit()

    response = client.post(
        f"/api/v1/offerings/{records['offering_a'].id}/sessions",
        headers={"Authorization": f"Bearer {_token(client)}"},
        json={"weekday": 1, "starts_at": "09:30:00", "ends_at": "10:30:00", "room": "R1"},
    )

    assert response.status_code == 409
