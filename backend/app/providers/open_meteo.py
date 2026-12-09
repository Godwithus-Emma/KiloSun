import time
from datetime import UTC, datetime
from typing import Any

import httpx

from app.providers.base import WeatherProvider

FORECAST_URL = "https://api.open-meteo.com/v1/forecast"
_CACHE_TTL_SECONDS = 600
_cache: dict[tuple[float, float, str, int, int], tuple[float, dict[str, Any]]] = {}


class OpenMeteoProvider(WeatherProvider):
    name = "Open-Meteo"
    capabilities = frozenset({"modelled_current", "hourly_forecast", "daily_forecast"})

    async def resolve_timezone(self, latitude: float, longitude: float) -> str:
        result = await self.get_forecast(latitude, longitude, "auto")
        timezone = result["data"].get("timezone")
        if not isinstance(timezone, str) or not timezone:
            raise ValueError("Open-Meteo did not return a timezone for these coordinates")
        auto_key = (round(latitude, 4), round(longitude, 4), "auto", 10, 0)
        location_key = (round(latitude, 4), round(longitude, 4), timezone, 10, 0)
        _cache[location_key] = _cache[auto_key]
        return timezone

    async def get_forecast(self, latitude: float, longitude: float, timezone: str, panel_tilt: int = 10, panel_azimuth: int = 0) -> dict[str, Any]:
        key = (round(latitude, 4), round(longitude, 4), timezone, panel_tilt, panel_azimuth)
        cached = _cache.get(key)
        now_mono = time.monotonic()
        if cached and now_mono - cached[0] < _CACHE_TTL_SECONDS:
            return cached[1]

        params = {
            "latitude": latitude,
            "longitude": longitude,
            "timezone": timezone,
            "forecast_days": 7,
            "current": ",".join([
                "temperature_2m", "relative_humidity_2m", "apparent_temperature",
                "precipitation", "rain", "weather_code", "cloud_cover", "pressure_msl", "uv_index",
                "wind_speed_10m", "wind_direction_10m", "wind_gusts_10m",
            ]),
            "hourly": ",".join([
                "temperature_2m", "precipitation_probability", "precipitation",
                "weather_code", "wind_speed_10m", "shortwave_radiation", "global_tilted_irradiance",
            ]),
            "daily": ",".join([
                "weather_code", "temperature_2m_max", "temperature_2m_min",
                "apparent_temperature_max", "apparent_temperature_min",
                "precipitation_sum", "precipitation_probability_max",
                "wind_speed_10m_max", "wind_gusts_10m_max",
                "wind_direction_10m_dominant", "sunrise", "sunset", "uv_index_max",
                "shortwave_radiation_sum",
            ]),
            "temperature_unit": "celsius",
            "wind_speed_unit": "kmh",
            "precipitation_unit": "mm",
            "tilt": panel_tilt,
            "azimuth": panel_azimuth,
        }
        async with httpx.AsyncClient(timeout=httpx.Timeout(12.0, connect=5.0)) as client:
            response = await client.get(FORECAST_URL, params=params)
        response.raise_for_status()
        payload = response.json()
        if not isinstance(payload, dict) or not isinstance(payload.get("current"), dict):
            raise ValueError("Open-Meteo returned an invalid forecast payload")
        result = {
            "data": payload,
            "retrieved_at": datetime.now(UTC),
        }
        _cache[key] = (now_mono, result)
        return result


open_meteo_provider = OpenMeteoProvider()

