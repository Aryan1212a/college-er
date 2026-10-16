# College ERP

A new college-first ERP codebase. It has its own database, migration history, API vocabulary, and Flutter app; it does not migrate or modify the School ERP database.

## Stack

- FastAPI + SQLAlchemy 2 + Alembic
- PostgreSQL
- Flutter mobile app

## Start the API and database

```sh
cp .env.example .env
# Edit .env and set unique database and JWT secrets before exposing this service.
docker compose up --build -d
docker compose exec api python seed.py
```

API docs: <http://localhost:8000/docs>

The seed is repeatable. Local demo accounts use `admin@college.edu`, `registrar@college.edu`, `faculty@college.edu`, and `student@college.edu`. Passwords come from `SEED_ADMIN_PASSWORD` and `SEED_DEMO_PASSWORD` in `.env`. Sign-in also requires college code `DEMO`.

## Run Flutter

```sh
cd mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Use `http://localhost:8000` on desktop, `http://10.0.2.2:8000` on the Android emulator, or an HTTPS API URL on iOS/production. For local web development, add the web origin to `CORS_ALLOWED_ORIGINS` in `.env`.

## College domain

Core records are colleges, users, departments, degree programs, academic terms, courses, term-specific course offerings, faculty assignments, course sessions, and student enrollments. Attendance and grades attach to a student's enrollment in an offering. Invoices attach to a student and term. Every academic record is scoped to a college.

Roles are `admin`, `registrar`, `faculty`, and `student`. Authentication is scoped by college code and email. Use Alembic for schema changes; the API intentionally does not create tables during application startup.

## Current API surface

- Identity: `POST /api/v1/auth/login`, `GET /api/v1/auth/me`, `GET/POST /api/v1/users`
- Catalog: `GET/POST /api/v1/departments`, `/programs`, `/terms`, `/courses`
- Registration: `GET/POST /api/v1/offerings`, `POST /api/v1/program-enrollments` and `/api/v1/enrollments`, course session management
- Academic records: faculty assessment, grade and attendance entry; student grades, invoices, offerings, and notices
- Operational: create invoices and notices, `GET /api/v1/health`

This is the initial foundation. Payment processing, admissions, transcripts, room conflict checking, and registrar workflows beyond catalog and enrollment are not implemented yet.
