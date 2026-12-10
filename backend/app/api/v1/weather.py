from datetime import UTC, date, datetime, timedelta
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.database.session import get_db
from app.models import Location, WeatherRecord
from app.schemas.weather import (
    ProviderStatus,
    WeatherHistoryRecord,
    WeatherHistoryResponse,
    WeatherProvenance,
    WeatherSnapshot,
)
from app.services.history_service import get_historical_weather
from app.services.weather_service import get_location_weather

router = APIRouter(prefix="/weather", tags=["weather"])


@router.get("", response_model=WeatherSnapshot)
async def location_weather(
    location_id: str = Query(min_length=36, max_length=36),
    panel_tilt: int = Query(default=10, ge=0, le=90),
    panel_azimuth: int = Query(default=0, ge=-180, le=180),
    db: Session = Depends(get_db),
) -> WeatherSnapshot:
    return await get_location_weather(location_id, db, panel_tilt, panel_azimuth)


@router.get("/history", response_model=WeatherHistoryResponse)
async def location_history(
    location_id: str = Query(min_length=36, max_length=36),
    start_date: date = Query(),
    end_date: date = Query(),
    db: Session = Depends(get_db),
) -> WeatherHistoryResponse:
    return await get_historical_weather(db, location_id, start_date, end_date)


@router.get("/yesterday", response_model=WeatherHistoryResponse)
async def yesterday_weather(
    location_id: str = Query(min_length=36, max_length=36),
    db: Session = Depends(get_db),
) -> WeatherHistoryResponse:
    location = db.get(Location, location_id)
    if location is None or not location.is_active:
        raise HTTPException(status_code=404, detail="Location not found")
    timezone = ZoneInfo(location.timezone)
    yesterday = datetime.now(timezone).date() - timedelta(days=1)
    history_error: HTTPException | None = None
    try:
        history = await get_historical_weather(db, location_id, yesterday, yesterday)
    except HTTPException as exc:
        history_error = exc
        history = None
    if history and any(
        record.period == "daily"
        and isinstance(record.values.get("shortwave_radiation_sum"), (int, float))
        for record in history.records
    ):
        return history

    # Archive reanalysis can lag. Use a previously saved forecast for that date
    # when available, and identify it as a forecast in the response.
    start_at = datetime.combine(yesterday, datetime.min.time(), tzinfo=timezone).astimezone(UTC)
    end_at = datetime.combine(yesterday + timedelta(days=1), datetime.min.time(), tzinfo=timezone).astimezone(UTC)
    forecast = db.scalar(
        select(WeatherRecord)
        .where(
            WeatherRecord.location_id == location_id,
            WeatherRecord.provider == "Open-Meteo",
            WeatherRecord.category == "forecast_daily",
            WeatherRecord.valid_at >= start_at,
            WeatherRecord.valid_at < end_at,
        )
        .order_by(WeatherRecord.retrieved_at.desc())
        .limit(1)
    )
    if forecast is None or not isinstance(forecast.data_json.get("shortwave_radiation_sum"), (int, float)):
        if history:
            return history
        if history_error:
            raise history_error
        assert history is not None
        return history

    retrieved_at = forecast.retrieved_at
    valid_at = forecast.valid_at
    if retrieved_at.tzinfo is None:
        retrieved_at = retrieved_at.replace(tzinfo=UTC)
    if valid_at.tzinfo is None:
        valid_at = valid_at.replace(tzinfo=UTC)
    local_retrieved = retrieved_at.astimezone(timezone).isoformat()
    return WeatherHistoryResponse(
        location={"id": location.id, "name": location.name, "timezone": location.timezone},
        records=[WeatherHistoryRecord(
            provider=forecast.provider,
            product="Saved Forecast API · Best Match",
            category="forecast",
            period="daily",
            timezone=forecast.timezone,
            retrieved_at=retrieved_at,
            valid_at=valid_at,
            valid_at_local=valid_at.astimezone(timezone).isoformat(),
            quality_status=forecast.quality_status,
            values=forecast.data_json,
        )],
        provenance=WeatherProvenance(
            provider="Open-Meteo",
            product="Saved Forecast API · Best Match",
            category="forecast",
            classification="Yesterday's estimate uses a saved forecast because historical reanalysis is not available yet.",
            retrieved_at=retrieved_at,
            retrieved_local=local_retrieved,
            timezone=location.timezone,
            attribution="Weather data by Open-Meteo, licensed under CC BY 4.0.",
        ),
        provider_status=ProviderStatus(
            name="Open-Meteo",
            status="available",
            detail="Yesterday uses a saved forecast; historical reanalysis is not available yet.",
        ),
    )

