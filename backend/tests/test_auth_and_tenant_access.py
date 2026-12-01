def login(client, email, college_code="COLA", password="correct-horse-battery"):
    return client.post(
        "/api/v1/auth/login",
        json={"college_code": college_code, "email": email, "password": password},
    )


def auth(token):
    return {"Authorization": f"Bearer {token}"}


def test_valid_login_returns_bearer_token(client, records):
    response = login(client, "admin@a.example")

    assert response.status_code == 200
    assert response.json()["token_type"] == "bearer"
    assert response.json()["user"]["role"] == "admin"


def test_invalid_login_is_rejected(client, records):
    response = login(client, "admin@a.example", password="wrong-password")

    assert response.status_code == 401
    assert response.json()["detail"] == "Invalid email or password"


def test_login_requires_matching_college_code(client, records):
    response = login(client, "admin@a.example", college_code="COLB")

    assert response.status_code == 401


def test_inactive_user_cannot_login(client, records, test_database):
    with test_database() as db:
        student = db.get(type(records["student_a"]), records["student_a"].id)
        student.active = False
        db.commit()

    response = login(client, "student@a.example")

    assert response.status_code == 401


def test_student_is_denied_manager_routes(client, records):
    token = login(client, "student@a.example").json()["access_token"]

    assert client.get("/api/v1/users", headers=auth(token)).status_code == 403
    assert client.post(
        "/api/v1/departments",
        headers=auth(token),
        json={"code": "BIO", "name": "Biology"},
    ).status_code == 403


def test_faculty_is_denied_user_administration(client, records):
    token = login(client, "faculty@a.example").json()["access_token"]

    assert client.get("/api/v1/users", headers=auth(token)).status_code == 403


def test_user_listing_is_scoped_to_signed_in_college(client, records):
    token = login(client, "admin@a.example").json()["access_token"]

    response = client.get("/api/v1/users", headers=auth(token))

    assert response.status_code == 200
    assert {row["email"] for row in response.json()} == {
        "admin@a.example",
        "student@a.example",
        "faculty@a.example",
    }


def test_college_list_only_includes_the_signed_in_college(client, records):
    token = login(client, "admin@a.example").json()["access_token"]

    response = client.get("/api/v1/colleges", headers=auth(token))

    assert response.status_code == 200
    assert response.json() == [{
        "id": records["college_a"].id,
        "name": "College A",
        "code": "COLA",
    }]


def test_invoice_list_is_restricted_to_managers(client, records):
    token = login(client, "student@a.example").json()["access_token"]

    response = client.get("/api/v1/invoices", headers=auth(token))

    assert response.status_code == 403


def test_foreign_college_records_cannot_be_read_or_updated(client, records):
    admin_token = login(client, "admin@a.example").json()["access_token"]
    student_token = login(client, "student@a.example").json()["access_token"]

    foreign_user = client.patch(
        f"/api/v1/users/{records['student_b'].id}",
        headers=auth(admin_token),
        json={"full_name": "Changed from A"},
    )
    foreign_offering = client.get(
        f"/api/v1/offerings/{records['offering_b'].id}/sessions",
        headers=auth(student_token),
    )

    assert foreign_user.status_code == 404
    assert foreign_offering.status_code == 404


def test_foreign_college_ids_cannot_be_used_in_enrollment_writes(client, records):
    admin_token = login(client, "admin@a.example").json()["access_token"]

    response = client.post(
        "/api/v1/enrollments",
        headers=auth(admin_token),
        json={"offering_id": records["offering_a"].id, "student_id": records["student_b"].id},
    )

    assert response.status_code == 404


def test_admin_can_reassign_course_offering_to_same_college_faculty(
    client, records, test_database
):
    from app.models import User

    with test_database() as db:
        faculty = User(
            college_id=records["college_a"].id,
            email="faculty2@a.example",
            full_name="Faculty 2",
            password_hash=records["faculty_a"].password_hash,
            role="faculty",
        )
        db.add(faculty)
        db.commit()
        faculty_id = faculty.id

    response = client.patch(
        f"/api/v1/offerings/{records['offering_a'].id}/faculty",
        headers=auth(login(client, "admin@a.example").json()["access_token"]),
        json={"faculty_id": faculty_id},
    )

    assert response.status_code == 200
    assert response.json()["faculty_id"] == faculty_id


def test_student_cannot_change_faculty_course_assignments(client, records):
    token = login(client, "student@a.example").json()["access_token"]

    response = client.patch(
        f"/api/v1/offerings/{records['offering_a'].id}/faculty",
        headers=auth(token),
        json={"faculty_id": records["faculty_a"].id},
    )

    assert response.status_code == 403
