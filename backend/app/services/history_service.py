from datetime import UTC, date, datetime, time, timedelta
from zoneinfo import ZoneInfo

import httpx
from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.models import Location
from app.providers.open_meteo_archive import open_meteo_archive
from app.repositories.weather_repository import list_weather_records, persist_historical_archive
from app.schemas.weather import (
    ProviderStatus,
    WeatherHistoryRecord,
    WeatherHistoryResponse,
    WeatherProvenance,
)


async def get_historical_weather(
    db: Session,
    location_id: str,
    start_date: date,
    end_date: date,
) -> WeatherHistoryResponse:
    location = db.get(Location, location_id)
    if location is None or not location.is_active:
        raise HTTPException(status_code=404, detail="Location not found")
    if start_date > end_date:
        raise HTTPException(status_code=422, detail="Start date must be on or before end date")
    if (end_date - start_date).days > 30:
        raise HTTPException(status_code=422, detail="Request up to 31 days of history at a time")

    timezone = ZoneInfo(location.timezone)
    start_at = datetime.combine(start_date, time.min, tzinfo=timezone).astimezone(UTC)
    end_at = datetime.combine(end_date + timedelta(days=1), time.min, tzinfo=timezone).astimezone(UTC)
    records = list_weather_records(db, location_id, start_at, end_at)
    if not records:
        try:
            result = await open_meteo_archive.get_historical_weather(
                location.latitude,
                location.longitude,
                location.timezone,
                start_date,
                end_date,
            )
            persist_historical_archive(db, location, result["data"], result["retrieved_at"])
            db.commit()
            records = list_weather_records(db, location_id, start_at, end_at)
        except httpx.TimeoutException as exc:
            db.rollback()
            raise HTTPException(status_code=504, detail="Historical weather request timed out.") from exc
        except httpx.HTTPError as exc:
            db.rollback()
            raise HTTPException(status_code=502, detail="Historical weather is temporarily unavailable.") from exc
        except (ValueError, KeyError, TypeError) as exc:
            db.rollback()
            raise HTTPException(status_code=502, detail="Historical provider returned invalid data.") from exc

    retrieved = max((record.retrieved_at for record in records), default=datetime.now(UTC))
    if retrieved.tzinfo is None:
        retrieved = retrieved.replace(tzinfo=UTC)
    record_rows = []
    for record in records:
        valid_at = record.valid_at
        retrieved_at = record.retrieved_at
        if valid_at.tzinfo is None:
            valid_at = valid_at.replace(tzinfo=UTC)
        if retrieved_at.tzinfo is None:
            retrieved_at = retrieved_at.replace(tzinfo=UTC)
        record_rows.append(
            WeatherHistoryRecord(
                provider=record.provider,
                product=record.product,
                category=record.category,
                period=record.period,
                timezone=record.timezone,
                retrieved_at=retrieved_at,
                valid_at=valid_at,
                valid_at_local=valid_at.astimezone(ZoneInfo(record.timezone)).isoformat(),
                quality_status=record.quality_status,
                values=record.data_json,
            )
        )
    return WeatherHistoryResponse(
        location={"id": location.id, "name": location.name, "timezone": location.timezone},
        records=record_rows,
        provenance=WeatherProvenance(
            provider="Open-Meteo",
            product="Historical Weather API · Best Match",
            category="reanalysis",
            classification="Historical reanalysis is a model reconstruction, not a direct station observation.",
            retrieved_at=retrieved,
            retrieved_local=retrieved.astimezone(timezone).isoformat(),
            timezone=location.timezone,
            attribution="Historical weather data by Open-Meteo, licensed under CC BY 4.0.",
        ),
        provider_status=ProviderStatus(
            name="Open-Meteo Historical Weather API",
            status="available" if records else "no_data",
            detail=f"{len(records)} stored reanalysis records" if records else "No records returned for this period",
        ),
    )
