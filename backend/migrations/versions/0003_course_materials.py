"""Add LMS course materials."""

from alembic import op
import sqlalchemy as sa

revision = "0003_course_materials"
down_revision = "0002_student_identifiers"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    if "course_materials" not in sa.inspect(bind).get_table_names():
        op.create_table(
            "course_materials",
            sa.Column("id", sa.Integer(), primary_key=True),
            sa.Column("college_id", sa.Integer(), sa.ForeignKey("colleges.id", ondelete="CASCADE"), nullable=False),
            sa.Column("offering_id", sa.Integer(), sa.ForeignKey("course_offerings.id", ondelete="CASCADE"), nullable=False),
            sa.Column("uploaded_by", sa.Integer(), sa.ForeignKey("users.id", ondelete="SET NULL"), nullable=True),
            sa.Column("title", sa.String(200), nullable=False),
            sa.Column("description", sa.Text(), nullable=True),
            sa.Column("filename", sa.String(255), nullable=False),
            sa.Column("content_type", sa.String(120), nullable=False),
            sa.Column("size_bytes", sa.Integer(), nullable=False),
            sa.Column("content", sa.LargeBinary(), nullable=False),
            sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        )
    indexes = {index["name"] for index in sa.inspect(bind).get_indexes("course_materials")}
    for name, column in (
        ("ix_course_materials_college_id", "college_id"),
        ("ix_course_materials_offering_id", "offering_id"),
    ):
        if name not in indexes:
            op.create_index(name, "course_materials", [column])


def downgrade() -> None:
    bind = op.get_bind()
    if "course_materials" not in sa.inspect(bind).get_table_names():
        return
    indexes = {index["name"] for index in sa.inspect(bind).get_indexes("course_materials")}
    for name in ("ix_course_materials_offering_id", "ix_course_materials_college_id"):
        if name in indexes:
            op.drop_index(name, table_name="course_materials")
    op.drop_table("course_materials")
