"""Add location metadata.

Revision ID: 0002_location_metadata
Revises: 0001_initial_locations
Create Date: 2026-12-04
"""
from alembic import op
import sqlalchemy as sa

revision = "0002_location_metadata"
down_revision = "0001_initial_locations"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("locations", sa.Column("country", sa.String(length=100), nullable=True))
    op.add_column("locations", sa.Column("region", sa.String(length=100), nullable=True))
    op.add_column("locations", sa.Column("city", sa.String(length=100), nullable=True))
    op.add_column("locations", sa.Column("elevation", sa.Float(), nullable=True))


def downgrade() -> None:
    op.drop_column("locations", "elevation")
    op.drop_column("locations", "city")
    op.drop_column("locations", "region")
    op.drop_column("locations", "country")

