import pytest
from pydantic import ValidationError

from app.schemas import UserCreate


def user_create(password):
    return UserCreate(
        email="student@example.com",
        full_name="Test Student",
        password=password,
        role="student",
    )


def test_user_password_accepts_eight_characters():
    assert user_create("12345678").password == "12345678"


def test_user_password_rejects_fewer_than_eight_characters():
    with pytest.raises(ValidationError):
        user_create("1234567")
