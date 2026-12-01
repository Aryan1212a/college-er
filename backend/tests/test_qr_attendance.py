from datetime import UTC, date, datetime, timedelta

import jwt


def auth(token):
    return {"Authorization": f"Bearer {token}"}


def login(client, email):
    response = client.post(
        "/api/v1/auth/login",
        json={
            "college_code": "COLA",
            "email": email,
            "password": "correct-horse-battery",
        },
    )
    return response.json()["access_token"]


def test_student_checks_in_with_faculty_qr_and_repeat_is_idempotent(client, records):
    qr = client.post(
        f"/api/v1/offerings/{records['offering_a'].id}/attendance/qr",
        headers=auth(login(client, "faculty@a.example")),
        json={"attended_on": "2026-11-23"},
    )
    assert qr.status_code == 200
    expires_at = datetime.fromisoformat(qr.json()["expires_at"])
    assert 0 < (expires_at - datetime.now(UTC)).total_seconds() <= 8
    payload = {"token": qr.json()["token"]}
    student_auth = auth(login(client, "student@a.example"))

    first = client.post("/api/v1/attendance/check-in", headers=student_auth, json=payload)
    second = client.post("/api/v1/attendance/check-in", headers=student_auth, json=payload)

    assert first.status_code == second.status_code == 200
    assert first.json() == {"attended_on": "2026-11-23", "status": "present"}
    assert second.json() == first.json()


def test_qr_check_in_rejects_unenrolled_student(client, records, test_database):
    from app.models import User

    with test_database() as db:
        student = User(
            college_id=records["college_a"].id,
            email="unenrolled@a.example",
            full_name="Unenrolled Student",
            password_hash=records["student_a"].password_hash,
            role="student",
            student_number="A-002",
        )
        db.add(student)
        db.commit()

    qr = client.post(
        f"/api/v1/offerings/{records['offering_a'].id}/attendance/qr",
        headers=auth(login(client, "faculty@a.example")),
        json={"attended_on": "2026-11-23"},
    )
    response = client.post(
        "/api/v1/attendance/check-in",
        headers=auth(login(client, "unenrolled@a.example")),
        json={"token": qr.json()["token"]},
    )

    assert response.status_code == 403


def test_qr_check_in_rejects_expired_token(client, records):
    token = jwt.encode(
        {
            "type": "attendance_qr",
            "offering_id": records["offering_a"].id,
            "college_id": records["college_a"].id,
            "attended_on": date(2026, 11, 23).isoformat(),
            "exp": datetime.now(UTC) - timedelta(seconds=1),
        },
        "test-only-signing-secret-not-for-deployments",
        algorithm="HS256",
    )
    response = client.post(
        "/api/v1/attendance/check-in",
        headers=auth(login(client, "student@a.example")),
        json={"token": token},
    )

    assert response.status_code == 400
