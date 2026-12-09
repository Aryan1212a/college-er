import pytest
from pydantic import ValidationError

from app.core.config import Settings


def test_local_development_defaults_remain_allowed():
    settings = Settings(
        _env_file=None,
        APP_ENV="development",
        JWT_SECRET="local-development-secret-change-before-deploy",
        DATABASE_URL="postgresql+psycopg://college:college@localhost/college_erp",
    )

    assert settings.APP_ENV == "development"


@pytest.mark.parametrize(
    "overrides",
    [
        {"JWT_SECRET": ""},
        {"JWT_SECRET": " " * 40},
        {"JWT_SECRET": "local-development-secret-change-before-deploy"},
        {"JWT_SECRET": "short-secret"},
        {"DATABASE_URL": "postgresql+psycopg://college:good-password@db/college_erp"},
        {"DATABASE_URL": "postgresql+psycopg://erp_user:college@db/college_erp"},
        {"DATABASE_URL": "postgresql+psycopg://erp_user:replace-this-for-real-use@db/college_erp"},
        {"DATABASE_URL": "postgresql+psycopg://erp_user@db/college_erp"},
        {"DATABASE_URL": ""},
    ],
)
def test_production_rejects_missing_or_placeholder_credentials(overrides):
    credentials = {
        "JWT_SECRET": "a-production-signing-secret-at-least-32-chars",
        "DATABASE_URL": "postgresql+psycopg://erp_user:strong-database-password@db/college_erp",
    }
    credentials.update(overrides)

    with pytest.raises(ValidationError):
        Settings(_env_file=None, APP_ENV="production", **credentials)


def test_production_accepts_explicit_non_placeholder_credentials():
    settings = Settings(
        _env_file=None,
        APP_ENV="production",
        JWT_SECRET="a-production-signing-secret-at-least-32-chars",
        DATABASE_URL="postgresql+psycopg://erp_user:strong-database-password@db/college_erp",
    )

    assert settings.APP_ENV == "production"


def test_neon_postgresql_url_uses_installed_psycopg_driver():
    settings = Settings(
        _env_file=None,
        DATABASE_URL="postgresql://erp_user:strong-database-password@ep.example-pooler.neon.tech/college?sslmode=require",
        DATABASE_URL_UNPOOLED="postgresql://erp_user:strong-database-password@ep.example.neon.tech/college?sslmode=require",
    )

    assert settings.DATABASE_URL.startswith("postgresql+psycopg://")
    assert settings.DATABASE_URL_UNPOOLED.startswith("postgresql+psycopg://")
