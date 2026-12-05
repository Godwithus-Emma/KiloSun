from datetime import UTC, datetime
import logging
from typing import Any
from zoneinfo import ZoneInfo

import httpx
from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.models import Location
from app.providers.open_meteo import open_meteo_provider
from app.repositories.weather_repository import persist_forecast_current, persist_forecast_snapshot
from app.schemas.weather import ProviderStatus, WeatherProvenance, WeatherSnapshot

logger = logging.getLogger(__name__)


def _rows_by_time(section: dict[str, Any], *, limit: int) -> list[dict[str, Any]]:
    times = section.get("time", [])
    return [
        {key: values[index] for key, values in section.items() if isinstance(values, list) and index < len(values)}
        for index, _ in enumerate(times[:limit])
    ]


async def get_location_weather(location_id: str, db: Session) -> WeatherSnapshot:
    location = db.get(Location, location_id)
    if location is None or not location.is_active:
        raise HTTPException(status_code=404, detail="Location not found")
    try:
        result = await open_meteo_provider.get_forecast(
            location.latitude,
            location.longitude,
            location.timezone,
        )
    except httpx.TimeoutException as exc:
        raise HTTPException(status_code=504, detail="Weather provider timed out. Try again shortly.") from exc
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail="Open-Meteo is temporarily unavailable.") from exc
    except (ValueError, KeyError, TypeError) as exc:
        raise HTTPException(status_code=502, detail="Open-Meteo returned invalid weather data.") from exc

    payload = result["data"]
    try:
        persist_forecast_snapshot(db, location, payload, result["retrieved_at"])
        persist_forecast_current(db, location, payload, result["retrieved_at"])
        db.commit()
    except Exception:
        db.rollback()
        logger.exception("Could not persist the Open-Meteo snapshot for %s", location_id)
    actual_timezone = payload.get("timezone") or location.timezone
    retrieved_at = result.get("retrieved_at") or datetime.now(UTC)
    retrieved_local = retrieved_at.astimezone(ZoneInfo(actual_timezone)).isoformat()
    return WeatherSnapshot(
        location={
            "id": location.id,
            "name": location.name,
            "latitude": payload.get("latitude", location.latitude),
            "longitude": payload.get("longitude", location.longitude),
            "timezone": actual_timezone,
        },
        current=payload["current"],
        hourly=_rows_by_time(payload.get("hourly", {}), limit=24),
        daily=_rows_by_time(payload.get("daily", {}), limit=7),
        provenance=WeatherProvenance(
            provider="Open-Meteo",
            product="Forecast API · Best Match",
            category="modelled_current_weather_and_forecast",
            classification="Current conditions are model estimates, not station observations.",
            retrieved_at=retrieved_at,
            retrieved_local=retrieved_local,
            timezone=actual_timezone,
            attribution="Weather data by Open-Meteo, licensed under CC BY 4.0.",
        ),
        provider_status=ProviderStatus(
            name="Open-Meteo",
            status="available",
            detail="Current model estimate and 7-day forecast",
        ),
    )

