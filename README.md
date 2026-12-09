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
# Set APP_ENV=production for deployment; production rejects placeholder secrets and database credentials.
docker compose up --build -d
docker compose exec api alembic upgrade head
docker compose exec api python seed.py
```

AI summaries, quizzes, and flashcards use OpenRouter. The course tutor searches uploaded course materials first and uses OpenRouter web search when they cannot support an answer; web citations appear separately from course citations. Set `OPENROUTER_API_KEY` in `.env`; the default model is `openrouter/free`. Web fallback uses OpenRouter credits for search and model usage. You can select a specific OpenRouter model with `OPENROUTER_MODEL`.

API docs: <http://localhost:8000/docs>

The seed is repeatable. Local demo accounts use `admin@college.edu`, `registrar@college.edu`, `faculty@college.edu`, and `student@college.edu`. Passwords come from `SEED_ADMIN_PASSWORD` and `SEED_DEMO_PASSWORD` in `.env`. Sign-in also requires college code `DEMO`.

## Run Flutter

```sh
cd mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Use `http://localhost:8000` on desktop, `http://10.0.2.2:8000` on the Android emulator, or an HTTPS API URL on iOS/production. Local browser origins on `localhost` or `127.0.0.1` are allowed on any port; add non-local origins to `CORS_ALLOWED_ORIGINS` in `.env`.

## College domain

Core records are colleges, users, departments, degree programs, academic terms, courses, term-specific course offerings, faculty assignments, course sessions, and student enrollments. Attendance and grades attach to a student's enrollment in an offering. Invoices attach to a student and term. Every academic record is scoped to a college.

Roles are `admin`, `registrar`, `faculty`, and `student`. Authentication is scoped by college code and email. Use Alembic for schema changes; the API intentionally does not create tables during application startup.

## Current API surface

- Identity: `POST /api/v1/auth/login`, `GET /api/v1/auth/me`, `GET/POST /api/v1/users`, `PATCH /api/v1/users/{id}`
- Catalog: `GET/POST /api/v1/departments`, `/programs`, `/terms`, `/courses`
- Registration: `GET/POST /api/v1/offerings`, `GET/POST /api/v1/program-enrollments`, `GET/POST /api/v1/enrollments`, course session management
- Academic records: faculty assessment, grade and attendance entry/review; faculty QR codes rotate every 5 seconds and expire after 8 seconds, and enrolled students can scan them to check in; student grades, invoices, offerings, and notices
- LMS: assigned faculty upload PDF, text, Word, or PowerPoint materials up to 20 MB; enrolled students can browse and download course materials
- AI study tools: enrolled students and assigned faculty can generate summaries, five-question quizzes, and flashcards from supported text based materials
- Operational: create invoices and notices, `GET /api/v1/health`

Managers can export attendance, enrollment, grade, and invoice reports as CSV files. New class sessions are checked for overlapping rooms, faculty, and course offerings. Payment processing, admissions, and registrar workflows beyond catalog and enrollment are not implemented yet.
