from pathlib import Path
import runpy

import pytest
from alembic.migration import MigrationContext
from alembic.operations import Operations
from sqlalchemy import create_engine, inspect


@pytest.mark.parametrize("create_from_models", [False, True])
def test_lms_migrations_handle_existing_or_missing_tables(create_from_models):
    from app.db.session import Base
    from app import models  # noqa: F401

    engine = create_engine("sqlite+pysqlite:///:memory:")
    if create_from_models:
        Base.metadata.create_all(engine)

    migrations = Path(__file__).parents[1] / "migrations" / "versions"
    with engine.begin() as connection:
        with Operations.context(MigrationContext.configure(connection)):
            runpy.run_path(str(migrations / "0003_course_materials.py"))["upgrade"]()
            runpy.run_path(str(migrations / "0004_material_chunks.py"))["upgrade"]()

    schema = inspect(engine)
    assert "course_materials" in schema.get_table_names()
    assert "material_chunks" in schema.get_table_names()
    assert {item["name"] for item in schema.get_indexes("course_materials")} >= {
        "ix_course_materials_college_id", "ix_course_materials_offering_id",
    }
    assert "ix_material_chunks_material_id" in {
        item["name"] for item in schema.get_indexes("material_chunks")
    }
    engine.dispose()
