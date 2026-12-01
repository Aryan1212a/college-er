from sqlalchemy import Boolean, ForeignKey, Integer, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.db.session import Base


class College(Base):
    __tablename__ = "colleges"

    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    code: Mapped[str] = mapped_column(String(30), unique=True, nullable=False)


class User(Base):
    __tablename__ = "users"
    __table_args__ = (
        UniqueConstraint("college_id", "email", name="uq_user_college_email"),
        UniqueConstraint("college_id", "student_number", name="uq_user_college_student_number"),
        UniqueConstraint("college_id", "erp_id", name="uq_user_college_erp_id"),
        UniqueConstraint("college_id", "admission_number", name="uq_user_college_admission_number"),
        UniqueConstraint("college_id", "roll_number", name="uq_user_college_roll_number"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    college_id: Mapped[int] = mapped_column(ForeignKey("colleges.id", ondelete="CASCADE"), index=True)
    email: Mapped[str] = mapped_column(String(255), nullable=False)
    full_name: Mapped[str] = mapped_column(String(200), nullable=False)
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    role: Mapped[str] = mapped_column(String(20), nullable=False)  # admin | registrar | faculty | student
    student_number: Mapped[str | None] = mapped_column(String(40))
    erp_id: Mapped[str | None] = mapped_column(String(40))
    admission_number: Mapped[str | None] = mapped_column(String(40))
    roll_number: Mapped[str | None] = mapped_column(String(40))
    active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
