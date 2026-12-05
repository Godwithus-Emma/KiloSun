from datetime import datetime
from typing import Any

from pydantic import BaseModel


class StationObservation(BaseModel):
    station_id: str
    station_name: str | None
    station_type: str
    latitude: float
    longitude: float
    elevation_m: float | None
    distance_km: float
    observation_time: datetime
    age_minutes: int
    temperature_c: float | None
    dewpoint_c: float | None
    wind_direction_degrees: int | str | None
    wind_speed_kt: float | None
    wind_gust_kt: float | None
    visibility_sm: float | str | None
    altimeter_hpa: float | None
    sea_level_pressure_hpa: float | None
    cloud_layers: list[dict[str, Any]]
    raw_metar: str
    suitability_score: float
    selection_reasons: list[str]


class NearbyStationsResponse(BaseModel):
    location: dict[str, Any]
    status: str
    detail: str
    source: str
    observations: list[StationObservation]
    selected_station_id: str | None

