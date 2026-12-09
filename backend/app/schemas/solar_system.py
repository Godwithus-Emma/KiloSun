from datetime import datetime

from pydantic import BaseModel, Field


class SolarSystemUpdate(BaseModel):
    name: str = Field(default="My solar system", min_length=1, max_length=120)
    panel_count: int = Field(default=8, ge=1, le=500)
    panel_watts: int = Field(default=400, ge=50, le=1000)
    peak_harvest_watts: int | None = Field(default=None, ge=0, le=500000)
    inverter_kw: float = Field(default=3.5, gt=0, le=500)
    battery_kwh: float = Field(default=5, ge=0, le=5000)
    panel_tilt: int = Field(default=10, ge=0, le=90)
    panel_azimuth: int = Field(default=0, ge=-180, le=180)


class SolarSystemRead(SolarSystemUpdate):
    id: str
    updated_at: datetime
