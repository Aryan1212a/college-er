from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    APP_NAME: str = "College ERP"
    DATABASE_URL: str = "postgresql+psycopg://college:college@localhost:5432/college_erp"
    JWT_SECRET: str = "local-development-secret-change-before-deploy"
    ACCESS_TOKEN_MINUTES: int = 60
    COLLEGE_NAME: str = "Demo College"
    SEED_ADMIN_EMAIL: str = "admin@college.edu"
    SEED_ADMIN_PASSWORD: str = "change-me-now"
    SEED_DEMO_PASSWORD: str = "change-me-now"
    CORS_ALLOWED_ORIGINS: str = "http://localhost,http://127.0.0.1"


settings = Settings()
