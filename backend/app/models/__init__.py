from app.models.academic import AcademicTerm, Course, CourseOffering, CourseSession, Department, Enrollment, Program, ProgramEnrollment
from app.models.identity import College, User
from app.models.records import Assessment, Attendance, FeeInvoice, Grade, Notice

__all__ = [
    "AcademicTerm", "Assessment", "Attendance", "College", "Course", "CourseOffering", "CourseSession",
    "Department", "Enrollment", "FeeInvoice", "Grade", "Notice", "Program", "ProgramEnrollment", "User",
]
