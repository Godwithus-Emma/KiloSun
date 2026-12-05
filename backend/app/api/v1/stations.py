from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.database.session import get_db
from app.schemas.station import NearbyStationsResponse
from app.services.station_service import get_nearby_station_observations

router = APIRouter(prefix="/stations", tags=["stations"])


@router.get("/nearby", response_model=NearbyStationsResponse)
async def nearby_stations(
    location_id: str = Query(min_length=36, max_length=36),
    db: Session = Depends(get_db),
) -> NearbyStationsResponse:
    return await get_nearby_station_observations(location_id, db)

