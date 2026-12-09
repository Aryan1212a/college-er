from io import BytesIO


def auth(client, email):
    response = client.post(
        "/api/v1/auth/login",
        json={
            "college_code": "COLA",
            "email": email,
            "password": "correct-horse-battery",
        },
    )
    return {"Authorization": f"Bearer {response.json()['access_token']}"}


def enroll_student(records, test_database):
    from app.models import Enrollment

    with test_database() as db:
        db.add(Enrollment(
            college_id=records["college_a"].id,
            offering_id=records["offering_a"].id,
            student_id=records["student_a"].id,
        ))
        db.commit()


def upload(client, records, headers):
    return client.post(
        f"/api/v1/offerings/{records['offering_a'].id}/materials",
        headers=headers,
        data={"title": "Lecture notes", "description": "Week one"},
        files={"file": ("lecture.pdf", BytesIO(b"pdf sample"), "application/pdf")},
    )


def test_faculty_uploads_and_enrolled_student_downloads_course_material(
    client, records, test_database
):
    enroll_student(records, test_database)
    uploaded = upload(client, records, auth(client, "faculty@a.example"))

    assert uploaded.status_code == 201
    material = uploaded.json()
    assert material["title"] == "Lecture notes"
    assert material["size_bytes"] == len(b"pdf sample")

    student_headers = auth(client, "student@a.example")
    listing = client.get(
        f"/api/v1/offerings/{records['offering_a'].id}/materials",
        headers=student_headers,
    )
    downloaded = client.get(
        f"/api/v1/materials/{material['id']}/download",
        headers=student_headers,
    )

    assert listing.status_code == 200
    assert [row["id"] for row in listing.json()] == [material["id"]]
    assert downloaded.status_code == 200
    assert downloaded.content == b"pdf sample"
    assert "attachment" in downloaded.headers["content-disposition"]


def test_course_materials_are_hidden_from_unenrolled_students(
    client, records
):
    uploaded = upload(client, records, auth(client, "faculty@a.example"))
    student_headers = auth(client, "student@a.example")

    listing = client.get(
        f"/api/v1/offerings/{records['offering_a'].id}/materials",
        headers=student_headers,
    )
    downloaded = client.get(
        f"/api/v1/materials/{uploaded.json()['id']}/download",
        headers=student_headers,
    )

    assert listing.status_code == downloaded.status_code == 403


def test_only_assigned_faculty_can_upload_materials(client, records):
    response = upload(client, records, auth(client, "admin@a.example"))

    assert response.status_code == 403


def test_upload_rejects_unsupported_file_types(client, records):
    response = client.post(
        f"/api/v1/offerings/{records['offering_a'].id}/materials",
        headers=auth(client, "faculty@a.example"),
        data={"title": "Executable"},
        files={"file": ("run.exe", BytesIO(b"not a course file"), "application/octet-stream")},
    )

    assert response.status_code == 422


def test_enrolled_student_can_generate_study_aid_from_material(
    client, records, test_database, monkeypatch
):
    from app.api import routes

    enroll_student(records, test_database)
    uploaded = client.post(
        f"/api/v1/offerings/{records['offering_a'].id}/materials",
        headers=auth(client, "faculty@a.example"),
        data={"title": "Lecture notes"},
        files={"file": ("lecture.txt", b"Course source", "text/plain")},
    )
    monkeypatch.setattr(routes.settings, "OPENROUTER_API_KEY", "test-key")
    monkeypatch.setattr(
        routes,
        "generate_learning_content",
        lambda *args: {"summary": "Grounded summary", "key_points": ["Point"] * 5},
    )

    response = client.post(
        f"/api/v1/materials/{uploaded.json()['id']}/learning-tools",
        headers=auth(client, "student@a.example"),
        json={"tool": "summary"},
    )

    assert response.status_code == 200
    assert response.json() == {
        "tool": "summary",
        "summary": "Grounded summary",
        "key_points": ["Point"] * 5,
    }


def test_course_tutor_retrieves_persists_and_cites_enrolled_course_material(
    client, records, test_database, monkeypatch
):
    from app.api import routes
    from app.models import MaterialChunk

    enroll_student(records, test_database)
    uploaded = client.post(
        f"/api/v1/offerings/{records['offering_a'].id}/materials",
        headers=auth(client, "faculty@a.example"),
        data={"title": "Cell division"},
        files={"file": ("biology.txt", b"Mitosis produces two genetically identical daughter cells.", "text/plain")},
    )
    monkeypatch.setattr(routes.settings, "OPENROUTER_API_KEY", "test-key")

    def answer(_key, _model, question, contexts):
        assert "mitosis" in question.casefold()
        return {"answer": "Mitosis produces two daughter cells.", "answerable": True,
                "citation_ids": [contexts[0]["id"], 999999]}

    monkeypatch.setattr(routes, "generate_tutor_answer", answer)
    response = client.post(
        f"/api/v1/offerings/{records['offering_a'].id}/tutor",
        headers=auth(client, "student@a.example"),
        json={"question": "What does mitosis produce?"},
    )

    assert response.status_code == 200
    assert response.json()["answer"] == "Mitosis produces two daughter cells."
    assert response.json()["sources"][0]["title"] == "Cell division"
    assert len(response.json()["sources"]) == 1
    with test_database() as db:
        assert db.query(MaterialChunk).count() == 1


def test_course_tutor_rejects_students_without_course_enrollment(client, records, monkeypatch):
    from app.api import routes

    uploaded = upload(client, records, auth(client, "faculty@a.example"))
    monkeypatch.setattr(routes.settings, "OPENROUTER_API_KEY", "test-key")
    response = client.post(
        f"/api/v1/offerings/{records['offering_a'].id}/tutor",
        headers=auth(client, "student@a.example"),
        json={"question": "What is in the lecture?"},
    )

    assert uploaded.status_code == 201
    assert response.status_code == 403
