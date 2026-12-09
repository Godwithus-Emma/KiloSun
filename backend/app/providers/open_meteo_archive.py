import time
from datetime import UTC, date, datetime
from typing import Any

import httpx

ARCHIVE_URL = "https://archive-api.open-meteo.com/v1/archive"
_CACHE_TTL_SECONDS = 6 * 60 * 60
_cache: dict[tuple[float, float, str, str, str], tuple[float, dict[str, Any]]] = {}


class OpenMeteoArchiveProvider:
    name = "Open-Meteo"
    capabilities = frozenset({"historical_reanalysis_hourly", "historical_reanalysis_daily"})

    async def get_historical_weather(
        self,
        latitude: float,
        longitude: float,
        timezone: str,
        start_date: date,
        end_date: date,
    ) -> dict[str, Any]:
        key = (round(latitude, 4), round(longitude, 4), timezone, start_date.isoformat(), end_date.isoformat())
        now = time.monotonic()
        if (cached := _cache.get(key)) and now - cached[0] < _CACHE_TTL_SECONDS:
            return cached[1]
        params = {
            "latitude": latitude,
            "longitude": longitude,
            "start_date": start_date.isoformat(),
            "end_date": end_date.isoformat(),
            "timezone": timezone,
            "hourly": ",".join([
                "temperature_2m", "relative_humidity_2m", "apparent_temperature",
                "precipitation", "rain", "weather_code", "cloud_cover",
                "pressure_msl", "wind_speed_10m", "wind_direction_10m", "wind_gusts_10m",
            ]),
            "daily": ",".join([
                "weather_code", "temperature_2m_max", "temperature_2m_min",
                "apparent_temperature_max", "apparent_temperature_min",
                "precipitation_sum", "wind_speed_10m_max", "sunrise", "sunset",
                "shortwave_radiation_sum",
            ]),
        }
        async with httpx.AsyncClient(timeout=httpx.Timeout(30.0, connect=5.0)) as client:
            response = await client.get(ARCHIVE_URL, params=params)
        response.raise_for_status()
        payload = response.json()
        if not isinstance(payload, dict):
            raise ValueError("Open-Meteo returned an invalid archive payload")
        result = {"data": payload, "retrieved_at": datetime.now(UTC)}
        _cache[key] = (now, result)
        return result


open_meteo_archive = OpenMeteoArchiveProvider()

