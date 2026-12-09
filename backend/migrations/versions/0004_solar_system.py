"""Save inverter and solar panel configuration.

Revision ID: 0004_solar_system
Revises: 0003_weather_records
Create Date: 2026-12-07
"""
from alembic import op
import sqlalchemy as sa

revision = "0004_solar_system"
down_revision = "0003_weather_records"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "solar_systems",
        sa.Column("id", sa.Uuid(as_uuid=False), primary_key=True),
        sa.Column("name", sa.String(length=120), nullable=False, server_default="My solar system"),
        sa.Column("panel_count", sa.Integer(), nullable=False, server_default="8"),
        sa.Column("panel_watts", sa.Integer(), nullable=False, server_default="400"),
        sa.Column("inverter_kw", sa.Float(), nullable=False, server_default="3.5"),
        sa.Column("battery_kwh", sa.Float(), nullable=False, server_default="5"),
        sa.Column("panel_tilt", sa.Integer(), nullable=False, server_default="10"),
        sa.Column("panel_azimuth", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )


def downgrade() -> None:
    op.drop_table("solar_systems")
