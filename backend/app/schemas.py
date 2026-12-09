from datetime import date, datetime, time
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field, model_validator


class LoginIn(BaseModel):
    college_code: str = Field(min_length=2, max_length=30)
    email: EmailStr
    password: str


class PasswordChangeIn(BaseModel):
    current_password: str
    new_password: str = Field(min_length=8, max_length=128)


class AdminPasswordResetIn(BaseModel):
    new_password: str = Field(min_length=8, max_length=128)


class UserCreate(BaseModel):
    email: EmailStr
    full_name: str = Field(min_length=2, max_length=200)
    password: str = Field(min_length=8, max_length=128)
    role: str = Field(pattern="^(registrar|faculty|student)$")
    student_number: str | None = Field(default=None, max_length=40)
    erp_id: str | None = Field(default=None, max_length=40)
    admission_number: str | None = Field(default=None, max_length=40)
    roll_number: str | None = Field(default=None, max_length=40)


class UserOut(BaseModel):
    id: int
    college_id: int
    email: EmailStr
    full_name: str
    role: str
    student_number: str | None
    erp_id: str | None
    admission_number: str | None
    roll_number: str | None
    active: bool
    model_config = ConfigDict(from_attributes=True)


class CollegeOut(BaseModel):
    id: int
    name: str
    code: str
    model_config = ConfigDict(from_attributes=True)


class UserUpdate(BaseModel):
    full_name: str | None = Field(default=None, min_length=2, max_length=200)
    email: EmailStr | None = None
    student_number: str | None = Field(default=None, max_length=40)
    erp_id: str | None = Field(default=None, max_length=40)
    admission_number: str | None = Field(default=None, max_length=40)
    roll_number: str | None = Field(default=None, max_length=40)
    active: bool | None = None


class TokenOut(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserOut


class DepartmentIn(BaseModel):
    code: str = Field(min_length=2, max_length=20)
    name: str = Field(min_length=2, max_length=150)


class DepartmentOut(DepartmentIn):
    id: int
    college_id: int
    model_config = ConfigDict(from_attributes=True)


class ProgramIn(BaseModel):
    department_id: int
    code: str = Field(min_length=2, max_length=20)
    name: str = Field(min_length=2, max_length=150)
    duration_years: int = Field(ge=1, le=10)


class ProgramOut(ProgramIn):
    id: int
    college_id: int
    model_config = ConfigDict(from_attributes=True)


class ProgramEnrollmentIn(BaseModel):
    program_id: int
    student_id: int
    started_on: date


class ProgramEnrollmentOut(ProgramEnrollmentIn):
    id: int
    college_id: int
    status: str
    model_config = ConfigDict(from_attributes=True)


class TermIn(BaseModel):
    name: str = Field(min_length=2, max_length=80)
    starts_on: date
    ends_on: date

    @model_validator(mode="after")
    def dates_are_ordered(self):
        if self.ends_on <= self.starts_on:
            raise ValueError("Term end date must be after start date")
        return self


class TermOut(TermIn):
    id: int
    college_id: int
    model_config = ConfigDict(from_attributes=True)


class CourseIn(BaseModel):
    department_id: int
    code: str = Field(min_length=2, max_length=20)
    title: str = Field(min_length=2, max_length=200)
    credits: Decimal = Field(gt=0, le=30)


class CourseOut(CourseIn):
    id: int
    college_id: int
    model_config = ConfigDict(from_attributes=True)


class OfferingIn(BaseModel):
    course_id: int
    term_id: int
    faculty_id: int
    section: str = Field(default="A", min_length=1, max_length=20)
    room: str | None = Field(default=None, max_length=60)
    capacity: int = Field(default=40, ge=1, le=1000)


class FacultyAssignmentIn(BaseModel):
    faculty_id: int | None


class OfferingOut(BaseModel):
    id: int
    course_id: int
    term_id: int
    faculty_id: int | None
    section: str
    room: str | None
    capacity: int
    course_code: str
    course_title: str
    term_name: str


class SessionIn(BaseModel):
    weekday: int = Field(ge=1, le=7)
    starts_at: time
    ends_at: time
    room: str | None = Field(default=None, max_length=60)

    @model_validator(mode="after")
    def times_are_ordered(self):
        if self.ends_at <= self.starts_at:
            raise ValueError("Session end time must be after start time")
        return self


class SessionOut(SessionIn):
    id: int
    offering_id: int
    model_config = ConfigDict(from_attributes=True)


class EnrollmentIn(BaseModel):
    offering_id: int
    student_id: int


class EnrollmentOut(BaseModel):
    id: int
    offering_id: int
    student_id: int
    status: str
    model_config = ConfigDict(from_attributes=True)


class AssessmentIn(BaseModel):
    title: str = Field(min_length=2, max_length=200)
    max_score: Decimal = Field(gt=0, le=10000)
    due_on: date | None = None


class GradeIn(BaseModel):
    enrollment_id: int
    score: Decimal = Field(ge=0)


class GradeOut(BaseModel):
    assessment_id: int
    enrollment_id: int
    score: Decimal
    model_config = ConfigDict(from_attributes=True)


class AttendanceIn(BaseModel):
    enrollment_id: int
    attended_on: date
    status: str = Field(pattern="^(present|absent|excused)$")


class AttendanceMarkIn(BaseModel):
    enrollment_id: int
    status: str = Field(pattern="^(present|absent|excused)$")


class AttendanceBatchIn(BaseModel):
    attended_on: date
    marks: list[AttendanceMarkIn] = Field(min_length=1)

    @model_validator(mode="after")
    def enrollment_ids_are_unique(self):
        ids = [mark.enrollment_id for mark in self.marks]
        if len(ids) != len(set(ids)):
            raise ValueError("Each enrollment can appear only once")
        return self


class AttendanceQrCreateIn(BaseModel):
    attended_on: date


class AttendanceCheckInIn(BaseModel):
    token: str = Field(min_length=1, max_length=4096)


class AttendanceQrOut(BaseModel):
    token: str
    expires_at: datetime


class LearningToolIn(BaseModel):
    tool: Literal["summary", "quiz", "flashcards"]


class TutorTurnIn(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(min_length=1, max_length=1500)


class TutorQuestionIn(BaseModel):
    question: str = Field(min_length=2, max_length=1500)
    history: list[TutorTurnIn] = Field(default_factory=list, max_length=8)


class InvoiceIn(BaseModel):
    student_id: int
    term_id: int
    description: str = Field(min_length=2, max_length=200)
    amount: Decimal = Field(gt=0, le=1_000_000_000)
    due_on: date


class NoticeIn(BaseModel):
    title: str = Field(min_length=2, max_length=200)
    body: str = Field(min_length=1, max_length=20_000)
    audience: str = Field(default="all", pattern="^(all|faculty|student|registrar)$")
