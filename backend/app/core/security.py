from datetime import UTC, datetime, timedelta

import jwt

from app.core.config import settings
from app.core.passwords import verify_password


def create_access_token(user_id: int, role: str, college_id: int) -> str:
    expires = datetime.now(UTC) + timedelta(minutes=settings.ACCESS_TOKEN_MINUTES)
    return jwt.encode(
        {"sub": str(user_id), "role": role, "college_id": college_id, "exp": expires},
        settings.JWT_SECRET,
        algorithm="HS256",
    )
