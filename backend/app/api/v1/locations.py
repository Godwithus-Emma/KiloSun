from uuid import UUID

import httpx
from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy import select, update
from sqlalchemy.orm import Session

from app.database.session import get_db
from app.models import Location
from app.providers.geocoding import reverse_location, search_locations
from app.providers.open_meteo import open_meteo_provider
from app.schemas.location import GeocodingResult, LocationCreate, LocationRead, LocationUpdate

router = APIRouter(prefix="/locations", tags=["locations"])


@router.get("", response_model=list[LocationRead])
def list_locations(db: Session = Depends(get_db)) -> list[Location]:
    return list(db.scalars(select(Location).where(Location.is_active.is_(True)).order_by(Location.is_primary.desc(), Location.name)))


@router.get("/search", response_model=list[GeocodingResult])
async def geocode_location(query: str = Query(min_length=2, max_length=120)) -> list[GeocodingResult]:
    try:
        return await search_locations(query)
    except httpx.TimeoutException as exc:
        raise HTTPException(status_code=504, detail="Location search timed out. Try again shortly.") from exc
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail="Location search is temporarily unavailable.") from exc
    except ValueError as exc:
        raise HTTPException(status_code=502, detail="Location search returned invalid data.") from exc


@router.get("/reverse", response_model=list[GeocodingResult])
async def reverse_geocode_location(
    latitude: float = Query(ge=-90, le=90),
    longitude: float = Query(ge=-180, le=180),
) -> list[GeocodingResult]:
    try:
        result = await reverse_location(latitude, longitude)
        return [result] if result else []
    except httpx.TimeoutException as exc:
        raise HTTPException(status_code=504, detail="Address lookup timed out. Try again shortly.") from exc
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail="Address lookup is temporarily unavailable.") from exc
    except ValueError as exc:
        raise HTTPException(status_code=502, detail="Address lookup returned invalid data.") from exc


@router.post("", response_model=LocationRead, status_code=status.HTTP_201_CREATED)
async def create_location(payload: LocationCreate, db: Session = Depends(get_db)) -> Location:
    if payload.is_primary:
        db.execute(update(Location).values(is_primary=False))
    try:
        timezone = payload.timezone or await open_meteo_provider.resolve_timezone(
            payload.latitude, payload.longitude
        )
    except httpx.TimeoutException as exc:
        raise HTTPException(status_code=504, detail="Timezone lookup timed out. Try again shortly.") from exc
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail="Could not resolve a timezone for these coordinates.") from exc
    except ValueError as exc:
        raise HTTPException(status_code=502, detail="Could not resolve a timezone for these coordinates.") from exc
    location = Location(
        **payload.model_dump(exclude={"timezone", "is_primary"}),
        timezone=timezone,
        is_primary=payload.is_primary or db.scalar(select(Location.id).limit(1)) is None,
    )
    db.add(location)
    db.commit()
    db.refresh(location)
    return location


@router.patch("/{location_id}", response_model=LocationRead)
async def update_location(location_id: UUID, payload: LocationUpdate, db: Session = Depends(get_db)) -> Location:
    location = db.get(Location, str(location_id))
    if location is None or not location.is_active:
        raise HTTPException(status_code=404, detail="Location not found")
    changes = payload.model_dump(exclude_unset=True)
    if "is_primary" in changes and changes["is_primary"]:
        db.execute(update(Location).where(Location.id != str(location_id)).values(is_primary=False))
    if changes.get("name") is not None:
        changes["name"] = changes["name"].strip()
        if not changes["name"]:
            raise HTTPException(status_code=422, detail="Location name cannot be blank")
    if ("latitude" in changes or "longitude" in changes) and "timezone" not in changes:
        lat = changes.get("latitude", location.latitude)
        lng = changes.get("longitude", location.longitude)
        try:
            changes["timezone"] = await open_meteo_provider.resolve_timezone(lat, lng)
        except httpx.TimeoutException as exc:
            raise HTTPException(status_code=504, detail="Timezone lookup timed out. Try again shortly.") from exc
        except (httpx.HTTPError, ValueError) as exc:
            raise HTTPException(status_code=502, detail="Could not resolve a timezone for these coordinates.") from exc
    for key, value in changes.items():
        setattr(location, key, value)
    db.commit()
    db.refresh(location)
    return location


@router.delete("/{location_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_location(location_id: UUID, db: Session = Depends(get_db)) -> Response:
    location = db.get(Location, str(location_id))
    if location is None or not location.is_active:
        raise HTTPException(status_code=404, detail="Location not found")
    location.is_active = False
    if location.is_primary:
        replacement = db.scalar(select(Location).where(Location.id != location.id, Location.is_active.is_(True)).order_by(Location.created_at).limit(1))
        if replacement:
            replacement.is_primary = True
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)

