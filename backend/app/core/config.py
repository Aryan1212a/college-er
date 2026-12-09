from typing import Literal

from pydantic import field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict
from sqlalchemy.engine import make_url


_PLACEHOLDER_JWT_SECRETS = {
    "local-development-secret-change-before-deploy",
    "local-only-secret-change-before-deployment",
    "replace-with-a-long-random-secret",
    "change-me",
    "change-me-now",
    "secret",
}
_PLACEHOLDER_DATABASE_CREDENTIALS = {
    "college",
    "postgres",
    "password",
    "change-me",
    "change-me-now",
    "replace-this-for-real-use",
    "user",
    "username",
}


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    APP_ENV: Literal["development", "test", "production"] = "development"
    APP_NAME: str = "College ERP"
    DATABASE_URL: str = "postgresql+psycopg://college:college@localhost:5432/college_erp"
    DATABASE_URL_UNPOOLED: str = ""
    JWT_SECRET: str = "local-development-secret-change-before-deploy"
    ACCESS_TOKEN_MINUTES: int = 60
    COLLEGE_NAME: str = "Demo College"
    SEED_ADMIN_EMAIL: str = "admin@college.edu"
    SEED_ADMIN_PASSWORD: str = "change-me-now"
    SEED_DEMO_PASSWORD: str = "change-me-now"
    OPENROUTER_API_KEY: str = ""
    OPENROUTER_MODEL: str = "openrouter/free"
    CORS_ALLOWED_ORIGINS: str = "http://localhost,http://127.0.0.1,http://localhost:5000,http://127.0.0.1:5000"

    @field_validator("DATABASE_URL", "DATABASE_URL_UNPOOLED", mode="before")
    @classmethod
    def use_psycopg_driver(cls, value: str | None) -> str | None:
        if isinstance(value, str) and value.startswith("postgres://"):
            return "postgresql+psycopg://" + value.removeprefix("postgres://")
        if isinstance(value, str) and value.startswith("postgresql://"):
            return "postgresql+psycopg://" + value.removeprefix("postgresql://")
        return value

    @model_validator(mode="after")
    def validate_production_credentials(self):
        if self.APP_ENV != "production":
            return self

        jwt_secret = self.JWT_SECRET.strip()
        if jwt_secret.lower() in _PLACEHOLDER_JWT_SECRETS or len(jwt_secret) < 32:
            raise ValueError("JWT_SECRET must be a non-placeholder value of at least 32 characters in production")

        try:
            database_url = make_url(self.DATABASE_URL)
        except Exception:
            raise ValueError("DATABASE_URL must contain valid production database credentials") from None
        username = (database_url.username or "").strip().lower()
        password = (database_url.password or "").strip().lower()
        if (
            not username
            or not password
            or username in _PLACEHOLDER_DATABASE_CREDENTIALS
            or password in _PLACEHOLDER_DATABASE_CREDENTIALS
        ):
            raise ValueError("DATABASE_URL must contain non-placeholder production database credentials")
        return self


settings = Settings()
