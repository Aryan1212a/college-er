from app.models.academic import AcademicTerm, Course, CourseOffering, CourseSession, Department, Enrollment, Program, ProgramEnrollment
from app.models.identity import College, User
from app.models.records import Assignment, AssignmentSubmission, Assessment, Attendance, CourseMaterial, FeeInvoice, Grade, MaterialChunk, Notice

__all__ = [
    "AcademicTerm", "Assignment", "AssignmentSubmission", "Assessment", "Attendance", "College", "Course", "CourseMaterial", "CourseOffering", "CourseSession",
    "Department", "Enrollment", "FeeInvoice", "Grade", "MaterialChunk", "Notice", "Program", "ProgramEnrollment", "User",
]
