from datetime import UTC, datetime, timedelta
import logging
from typing import Any
from zoneinfo import ZoneInfo

import httpx
from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import Location, WeatherRecord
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


async def get_location_weather(location_id: str, db: Session, panel_tilt: int = 10, panel_azimuth: int = 0) -> WeatherSnapshot:
    location = db.get(Location, location_id)
    if location is None or not location.is_active:
        raise HTTPException(status_code=404, detail="Location not found")
    try:
        result = await open_meteo_provider.get_forecast(
            location.latitude,
            location.longitude,
            location.timezone,
            panel_tilt,
            panel_azimuth,
        )
    except httpx.TimeoutException as exc:
        if cached := _saved_forecast(db, location):
            return cached
        raise HTTPException(status_code=504, detail="Weather provider timed out. Try again shortly.") from exc
    except httpx.ConnectError as exc:
        if cached := _saved_forecast(db, location):
            return cached
        raise HTTPException(
            status_code=502,
            detail="Cannot reach Open-Meteo. Check the API server's internet or DNS connection.",
        ) from exc
    except httpx.HTTPError as exc:
        if cached := _saved_forecast(db, location):
            return cached
        raise HTTPException(status_code=502, detail="Open-Meteo is temporarily unavailable.") from exc
    except (ValueError, KeyError, TypeError) as exc:
        if cached := _saved_forecast(db, location):
            return cached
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
        hourly=_rows_by_time(payload.get("hourly", {}), limit=24 * 7),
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


def _saved_forecast(db: Session, location: Location) -> WeatherSnapshot | None:
    """Return a clearly marked saved forecast during a brief provider outage."""
    latest_hour = db.scalar(
        select(WeatherRecord)
        .where(
            WeatherRecord.location_id == location.id,
            WeatherRecord.provider == "Open-Meteo",
            WeatherRecord.category == "forecast",
            WeatherRecord.period == "hourly",
        )
        .order_by(WeatherRecord.retrieved_at.desc())
        .limit(1)
    )
    if latest_hour is None:
        return None
    retrieved_at = latest_hour.retrieved_at
    if retrieved_at.tzinfo is None:
        retrieved_at = retrieved_at.replace(tzinfo=UTC)
    if datetime.now(UTC) - retrieved_at > timedelta(hours=48):
        return None

    snapshot_rows = list(
        db.scalars(
            select(WeatherRecord).where(
                WeatherRecord.location_id == location.id,
                WeatherRecord.provider == "Open-Meteo",
                WeatherRecord.source_key == latest_hour.source_key,
                WeatherRecord.category.in_(["forecast", "forecast_daily"]),
            )
        )
    )
    current = db.scalar(
        select(WeatherRecord).where(
            WeatherRecord.location_id == location.id,
            WeatherRecord.provider == "Open-Meteo",
            WeatherRecord.category == "modelled_current",
            WeatherRecord.source_key == latest_hour.source_key,
        )
    )
    if current is None:
        return None
    timezone = ZoneInfo(location.timezone)

    def row(record: WeatherRecord) -> dict[str, Any]:
        valid_at = record.valid_at
        if valid_at.tzinfo is None:
            valid_at = valid_at.replace(tzinfo=UTC)
        local_time = valid_at.astimezone(timezone)
        value = local_time.date().isoformat() if record.period == "daily" else local_time.isoformat(timespec="minutes")
        return {"time": value, **record.data_json}

    hourly = [row(item) for item in snapshot_rows if item.period == "hourly"]
    daily = [row(item) for item in snapshot_rows if item.period == "daily"]
    if not hourly or not daily:
        return None
    hourly.sort(key=lambda item: item["time"])
    daily.sort(key=lambda item: item["time"])
    retrieved_local = retrieved_at.astimezone(timezone).isoformat()
    return WeatherSnapshot(
        location={
            "id": location.id,
            "name": location.name,
            "latitude": location.latitude,
            "longitude": location.longitude,
            "timezone": location.timezone,
        },
        current=current.data_json,
        hourly=hourly,
        daily=daily,
        provenance=WeatherProvenance(
            provider="Open-Meteo",
            product="Saved forecast · Best Match",
            category="cached_modelled_current_weather_and_forecast",
            classification="This is a saved model forecast, not a live update or station observation.",
            retrieved_at=retrieved_at,
            retrieved_local=retrieved_local,
            timezone=location.timezone,
            attribution="Weather data by Open-Meteo, licensed under CC BY 4.0.",
        ),
        provider_status=ProviderStatus(
            name="Open-Meteo",
            status="stale",
            detail=f"Showing the last saved forecast from {retrieved_local}; live weather is temporarily unavailable.",
        ),
    )

