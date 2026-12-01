"""Add college student identifiers."""

from alembic import op
import sqlalchemy as sa

revision = "0002_student_identifiers"
down_revision = "0001_college_academics"
branch_labels = None
depends_on = None


def upgrade() -> None:
    inspector = sa.inspect(op.get_bind())
    columns = {column["name"] for column in inspector.get_columns("users")}
    for column in ("erp_id", "admission_number", "roll_number"):
        if column not in columns:
            op.add_column("users", sa.Column(column, sa.String(40), nullable=True))
    constraints = {item["name"] for item in inspector.get_unique_constraints("users")}
    for column, constraint in (
        ("erp_id", "uq_user_college_erp_id"),
        ("admission_number", "uq_user_college_admission_number"),
        ("roll_number", "uq_user_college_roll_number"),
    ):
        if constraint not in constraints:
            op.create_unique_constraint(constraint, "users", ["college_id", column])


def downgrade() -> None:
    for column, constraint in (
        ("roll_number", "uq_user_college_roll_number"),
        ("admission_number", "uq_user_college_admission_number"),
        ("erp_id", "uq_user_college_erp_id"),
    ):
        op.drop_constraint(constraint, "users", type_="unique")
        op.drop_column("users", column)
