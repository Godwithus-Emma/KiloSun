"""Copy this checkout's saved data into an empty Supabase database.

Run from the repository root with backend/.venv/bin/python. The target URL is
prompted with input hidden and is never written to disk or printed.
"""

from __future__ import annotations

from getpass import getpass
from pathlib import Path
import sys
from typing import TypeVar

from sqlalchemy import Engine, create_engine, inspect, select
from sqlalchemy.orm import Session, sessionmaker

BACKEND_ROOT = Path(__file__).resolve().parents[1]
SOURCE_DB = BACKEND_ROOT / "weather.db"
sys.path.insert(0, str(BACKEND_ROOT))

from app.models import Location, SolarSystem, WeatherRecord  # noqa: E402

Model = TypeVar("Model", Location, SolarSystem, WeatherRecord)


def normalize_database_url(url: str) -> str:
    url = url.strip()
    if not url or "[YOUR-PASSWORD]" in url:
        raise ValueError("Enter the complete Supabase connection string and password.")
    if url.startswith("postgres://"):
        return url.replace("postgres://", "postgresql+psycopg://", 1)
    if url.startswith("postgresql://"):
        return url.replace("postgresql://", "postgresql+psycopg://", 1)
    if url.startswith("postgresql+psycopg://"):
        return url
    raise ValueError("The target must be a Supabase PostgreSQL connection string.")


def copy_row(row: Model, model: type[Model]) -> Model:
    values = {column.name: getattr(row, column.name) for column in model.__table__.columns}
    return model(**values)


def is_unmodified_default(system: SolarSystem) -> bool:
    return (
        system.name == "My solar system"
        and system.panel_count == 8
        and system.panel_watts == 400
        and system.peak_harvest_watts is None
        and system.inverter_kw == 3.5
        and system.battery_kwh == 5.0
        and system.panel_tilt == 10
        and system.panel_azimuth == 0
    )


def require_target_tables(engine: Engine) -> None:
    table_names = set(inspect(engine).get_table_names())
    required = {"locations", "weather_records", "solar_systems"}
    missing = required - table_names
    if missing:
        raise RuntimeError(
            "The Supabase schema is not ready. Redeploy the API so Alembic can "
            "create its tables, then run this import again."
        )


def main() -> int:
    if not SOURCE_DB.is_file():
        print(f"Local database not found: {SOURCE_DB}")
        return 1

    print("This will copy local locations, solar setup, and weather history to Supabase.")
    print("It stops if Supabase already contains locations or weather history.")
    target_url = getpass("Paste the complete Supabase Session pooler URI (input hidden): ")
    try:
        target_url = normalize_database_url(target_url)
    except ValueError as error:
        print(error)
        return 1

    source_engine = create_engine(
        f"sqlite:///{SOURCE_DB}", connect_args={"check_same_thread": False}
    )
    target_engine = create_engine(target_url, pool_pre_ping=True)
    SourceSession = sessionmaker(bind=source_engine, autoflush=False, autocommit=False)
    TargetSession = sessionmaker(bind=target_engine, autoflush=False, autocommit=False)

    try:
        require_target_tables(target_engine)
        with SourceSession() as source:
            locations = list(source.scalars(select(Location).order_by(Location.created_at)))
            records = list(source.scalars(select(WeatherRecord).order_by(WeatherRecord.valid_at)))
            systems = list(source.scalars(select(SolarSystem).order_by(SolarSystem.updated_at)))

        if not locations:
            print("No local locations were found; nothing to import.")
            return 0

        with TargetSession.begin() as target:
            existing_locations = target.scalar(select(Location.id).limit(1))
            existing_records = target.scalar(select(WeatherRecord.id).limit(1))
            remote_systems = list(target.scalars(select(SolarSystem)))

            if existing_locations or existing_records:
                raise RuntimeError(
                    "Supabase already contains locations or weather history. "
                    "Nothing was changed; this importer only runs against an empty data store."
                )
            if len(remote_systems) > 1 or (
                remote_systems and not is_unmodified_default(remote_systems[0])
            ):
                raise RuntimeError(
                    "Supabase contains a saved solar setup. Nothing was changed."
                )

            if remote_systems:
                target.delete(remote_systems[0])

            target.add_all(copy_row(row, Location) for row in locations)
            target.flush()
            target.add_all(copy_row(row, WeatherRecord) for row in records)
            target.add_all(copy_row(row, SolarSystem) for row in systems)

        print(
            f"Imported {len(locations)} locations, {len(systems)} solar setup(s), "
            f"and {len(records)} weather records."
        )
        return 0
    except Exception as error:
        print(f"Import stopped: {error}")
        return 1
    finally:
        source_engine.dispose()
        target_engine.dispose()


if __name__ == "__main__":
    raise SystemExit(main())
