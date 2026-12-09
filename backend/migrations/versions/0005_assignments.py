"""Add assignments and student submissions."""

from alembic import op
import sqlalchemy as sa


revision = "0005_assignments"
down_revision = "0004_material_chunks"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    tables = set(sa.inspect(bind).get_table_names())
    if "assignments" not in tables:
        op.create_table(
            "assignments",
            sa.Column("id", sa.Integer(), primary_key=True),
            sa.Column("college_id", sa.Integer(), sa.ForeignKey("colleges.id", ondelete="CASCADE"), nullable=False),
            sa.Column("offering_id", sa.Integer(), sa.ForeignKey("course_offerings.id", ondelete="CASCADE"), nullable=False),
            sa.Column("created_by", sa.Integer(), sa.ForeignKey("users.id", ondelete="SET NULL"), nullable=True),
            sa.Column("title", sa.String(200), nullable=False),
            sa.Column("description", sa.Text(), nullable=True),
            sa.Column("due_on", sa.Date(), nullable=True),
            sa.Column("max_score", sa.Numeric(7, 2), nullable=False, server_default="100"),
            sa.Column("filename", sa.String(255), nullable=True),
            sa.Column("content_type", sa.String(120), nullable=True),
            sa.Column("size_bytes", sa.Integer(), nullable=True),
            sa.Column("content", sa.LargeBinary(), nullable=True),
            sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        )
    if "assignment_submissions" not in tables:
        op.create_table(
            "assignment_submissions",
            sa.Column("id", sa.Integer(), primary_key=True),
            sa.Column("college_id", sa.Integer(), sa.ForeignKey("colleges.id", ondelete="CASCADE"), nullable=False),
            sa.Column("assignment_id", sa.Integer(), sa.ForeignKey("assignments.id", ondelete="CASCADE"), nullable=False),
            sa.Column("enrollment_id", sa.Integer(), sa.ForeignKey("enrollments.id", ondelete="CASCADE"), nullable=False),
            sa.Column("filename", sa.String(255), nullable=False),
            sa.Column("content_type", sa.String(120), nullable=False),
            sa.Column("size_bytes", sa.Integer(), nullable=False),
            sa.Column("content", sa.LargeBinary(), nullable=False),
            sa.Column("submitted_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
            sa.UniqueConstraint("assignment_id", "enrollment_id", name="uq_assignment_submission_enrollment"),
        )
    for table, column in (("assignments", "college_id"), ("assignments", "offering_id"),
                          ("assignment_submissions", "college_id"), ("assignment_submissions", "assignment_id"),
                          ("assignment_submissions", "enrollment_id")):
        indexes = {item["name"] for item in sa.inspect(bind).get_indexes(table)}
        name = f"ix_{table}_{column}"
        if name not in indexes:
            op.create_index(name, table, [column])


def downgrade() -> None:
    bind = op.get_bind()
    for table in ("assignment_submissions", "assignments"):
        if table not in sa.inspect(bind).get_table_names():
            continue
        for index in sa.inspect(bind).get_indexes(table):
            if index["name"].startswith(f"ix_{table}_"):
                op.drop_index(index["name"], table_name=table)
        op.drop_table(table)
