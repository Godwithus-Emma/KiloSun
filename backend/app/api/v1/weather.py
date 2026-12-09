from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app.database.session import get_db
from app.models import Location
from app.schemas.weather import WeatherHistoryResponse, WeatherSnapshot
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
    yesterday = datetime.now(ZoneInfo(location.timezone)).date() - timedelta(days=1)
    return await get_historical_weather(db, location_id, yesterday, yesterday)

