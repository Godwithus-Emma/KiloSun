"""Store historical records and archived forecast snapshots.

Revision ID: 0003_weather_records
Revises: 0002_location_metadata
Create Date: 2026-12-04
"""
from alembic import op
import sqlalchemy as sa

revision = "0003_weather_records"
down_revision = "0002_location_metadata"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "weather_records",
        sa.Column("id", sa.Uuid(as_uuid=False), primary_key=True),
        sa.Column("location_id", sa.Uuid(as_uuid=False), sa.ForeignKey("locations.id", ondelete="CASCADE"), nullable=False),
        sa.Column("provider", sa.String(length=80), nullable=False),
        sa.Column("product", sa.String(length=120), nullable=False),
        sa.Column("category", sa.String(length=40), nullable=False),
        sa.Column("period", sa.String(length=16), nullable=False),
        sa.Column("source_key", sa.String(length=80), nullable=False),
        sa.Column("latitude", sa.Float(), nullable=False),
        sa.Column("longitude", sa.Float(), nullable=False),
        sa.Column("timezone", sa.String(length=64), nullable=False),
        sa.Column("retrieved_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("issued_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("valid_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("quality_status", sa.String(length=24), nullable=False),
        sa.Column("data_json", sa.JSON(), nullable=False),
        sa.UniqueConstraint(
            "location_id", "provider", "category", "period", "valid_at", "source_key",
            name="uq_weather_record_source_time",
        ),
    )
    op.create_index("ix_weather_records_location_valid_at", "weather_records", ["location_id", "valid_at"])


def downgrade() -> None:
    op.drop_index("ix_weather_records_location_valid_at", table_name="weather_records")
    op.drop_table("weather_records")

