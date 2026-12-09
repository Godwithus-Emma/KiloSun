from datetime import datetime
from uuid import uuid4

from sqlalchemy import DateTime, Float, Integer, String, Uuid, func
from sqlalchemy.orm import Mapped, mapped_column

from app.database.base import Base


class SolarSystem(Base):
    """Saved inverter and panel setup for the current installation."""

    __tablename__ = "solar_systems"

    id: Mapped[str] = mapped_column(Uuid(as_uuid=False), primary_key=True, default=lambda: str(uuid4()))
    name: Mapped[str] = mapped_column(String(120), nullable=False, default="My solar system")
    panel_count: Mapped[int] = mapped_column(Integer, nullable=False, default=8)
    panel_watts: Mapped[int] = mapped_column(Integer, nullable=False, default=400)
    peak_harvest_watts: Mapped[int | None] = mapped_column(Integer, nullable=True)
    inverter_kw: Mapped[float] = mapped_column(Float, nullable=False, default=3.5)
    battery_kwh: Mapped[float] = mapped_column(Float, nullable=False, default=5.0)
    panel_tilt: Mapped[int] = mapped_column(Integer, nullable=False, default=10)
    panel_azimuth: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)
