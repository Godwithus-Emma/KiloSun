from datetime import UTC, datetime

import httpx
from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models import Location
from app.providers.awc_metar import get_metars_near, normalize_and_rank
from app.repositories.weather_repository import persist_station_observations
from app.schemas.station import NearbyStationsResponse, StationObservation


async def get_nearby_station_observations(location_id: str, db: Session) -> NearbyStationsResponse:
    location = db.get(Location, location_id)
    if location is None or not location.is_active:
        raise HTTPException(status_code=404, detail="Location not found")
    if not get_settings().awc_metar_enabled:
        return NearbyStationsResponse(
            location={"id": location.id, "name": location.name, "latitude": location.latitude, "longitude": location.longitude},
            status="disabled",
            detail="Aviation Weather Center observations are disabled by server configuration.",
            source="Aviation Weather Center Data API",
            observations=[],
            selected_station_id=None,
        )
    try:
        raw_reports = await get_metars_near(location.latitude, location.longitude)
    except httpx.TimeoutException as exc:
        raise HTTPException(status_code=504, detail="Airport observation request timed out.") from exc
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail="Aviation Weather Center is temporarily unavailable.") from exc
    except ValueError as exc:
        raise HTTPException(status_code=502, detail="Aviation Weather Center returned invalid data.") from exc

    observations = normalize_and_rank(
        raw_reports,
        location.latitude,
        location.longitude,
        location.elevation,
    )
    if observations:
        persist_station_observations(db, location, observations, datetime.now(UTC))
        db.commit()
    return NearbyStationsResponse(
        location={"id": location.id, "name": location.name, "latitude": location.latitude, "longitude": location.longitude},
        status="available" if observations else "no_data",
        detail=f"{len(observations)} recent airport report(s) within 260 km; nearest suitable: {observations[0]['station_id']}" if observations else "No recent METAR or SPECI reports were found in the search area.",
        source="Aviation Weather Center Data API",
        observations=[StationObservation.model_validate(item) for item in observations],
        selected_station_id=observations[0]["station_id"] if observations else None,
    )
