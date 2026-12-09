"""Add persisted text chunks for course RAG."""

from alembic import op
import sqlalchemy as sa


revision = "0004_material_chunks"
down_revision = "0003_course_materials"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "material_chunks",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("material_id", sa.Integer(), sa.ForeignKey("course_materials.id", ondelete="CASCADE"), nullable=False),
        sa.Column("chunk_index", sa.Integer(), nullable=False),
        sa.Column("content", sa.Text(), nullable=False),
        sa.UniqueConstraint("material_id", "chunk_index", name="uq_material_chunk_index"),
    )
    op.create_index("ix_material_chunks_material_id", "material_chunks", ["material_id"])


def downgrade() -> None:
    op.drop_index("ix_material_chunks_material_id", table_name="material_chunks")
    op.drop_table("material_chunks")
