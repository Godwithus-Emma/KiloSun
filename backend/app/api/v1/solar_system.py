from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.database.session import get_db
from app.models import SolarSystem
from app.schemas.solar_system import SolarSystemRead, SolarSystemUpdate

router = APIRouter(prefix="/solar-system", tags=["solar system"])


@router.get("", response_model=SolarSystemRead)
def get_solar_system(db: Session = Depends(get_db)) -> SolarSystem:
    system = db.scalar(select(SolarSystem).limit(1))
    if system is None:
        system = SolarSystem()
        db.add(system)
        db.commit()
        db.refresh(system)
    return system


@router.put("", response_model=SolarSystemRead)
def save_solar_system(payload: SolarSystemUpdate, db: Session = Depends(get_db)) -> SolarSystem:
    system = db.scalar(select(SolarSystem).limit(1))
    if system is None:
        system = SolarSystem()
        db.add(system)
    for key, value in payload.model_dump().items():
        setattr(system, key, value)
    db.commit()
    db.refresh(system)
    return system
