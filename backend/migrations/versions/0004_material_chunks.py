"""Add persisted text chunks for course RAG."""

from alembic import op
import sqlalchemy as sa


revision = "0004_material_chunks"
down_revision = "0003_course_materials"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    if "material_chunks" not in sa.inspect(bind).get_table_names():
        op.create_table(
            "material_chunks",
            sa.Column("id", sa.Integer(), primary_key=True),
            sa.Column("material_id", sa.Integer(), sa.ForeignKey("course_materials.id", ondelete="CASCADE"), nullable=False),
            sa.Column("chunk_index", sa.Integer(), nullable=False),
            sa.Column("content", sa.Text(), nullable=False),
            sa.UniqueConstraint("material_id", "chunk_index", name="uq_material_chunk_index"),
        )
    indexes = {index["name"] for index in sa.inspect(bind).get_indexes("material_chunks")}
    if "ix_material_chunks_material_id" not in indexes:
        op.create_index("ix_material_chunks_material_id", "material_chunks", ["material_id"])


def downgrade() -> None:
    bind = op.get_bind()
    if "material_chunks" not in sa.inspect(bind).get_table_names():
        return
    indexes = {index["name"] for index in sa.inspect(bind).get_indexes("material_chunks")}
    if "ix_material_chunks_material_id" in indexes:
        op.drop_index("ix_material_chunks_material_id", table_name="material_chunks")
    op.drop_table("material_chunks")
