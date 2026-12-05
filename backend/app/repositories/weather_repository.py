from datetime import UTC, datetime
from zoneinfo import ZoneInfo

from sqlalchemy import delete, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from sqlalchemy.orm import Session

from app.models import Location, WeatherRecord


def _to_utc(value: str, timezone: str) -> datetime:
    parsed = datetime.fromisoformat(value)
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=ZoneInfo(timezone))
    return parsed.astimezone(UTC)


def persist_forecast_snapshot(
    db: Session,
    location: Location,
    payload: dict,
    retrieved_at: datetime,
) -> int:
    timezone = payload.get("timezone") or location.timezone
    issued_at = retrieved_at.astimezone(UTC)
    issue_key = issued_at.isoformat(timespec="minutes")
    records: list[dict] = []
    for period, category in (("hourly", "forecast"), ("daily", "forecast_daily")):
        section = payload.get(period, {})
        times = section.get("time", [])
        for index, valid in enumerate(times):
            values = {
                key: rows[index]
                for key, rows in section.items()
                if key != "time" and isinstance(rows, list) and index < len(rows)
            }
            records.append({
                "location_id": location.id,
                "provider": "Open-Meteo",
                "product": "Forecast API · Best Match",
                "category": category,
                "period": period,
                "source_key": issue_key,
                "latitude": payload.get("latitude", location.latitude),
                "longitude": payload.get("longitude", location.longitude),
                "timezone": timezone,
                "retrieved_at": retrieved_at,
                "issued_at": issued_at,
                "valid_at": _to_utc(valid, timezone),
                "quality_status": "good",
                "data_json": values,
            })
    if not records:
        return 0
    statement = sqlite_insert(WeatherRecord).values(records).on_conflict_do_nothing(
        index_elements=["location_id", "provider", "category", "period", "valid_at", "source_key"]
    ) if db.bind and db.bind.dialect.name == "sqlite" else pg_insert(WeatherRecord).values(records).on_conflict_do_nothing(
        index_elements=["location_id", "provider", "category", "period", "valid_at", "source_key"]
    )
    result = db.execute(statement)
    return result.rowcount or 0


def persist_historical_archive(
    db: Session,
    location: Location,
    payload: dict,
    retrieved_at: datetime,
) -> int:
    timezone = payload.get("timezone") or location.timezone
    records: list[dict] = []
    for period in ("hourly", "daily"):
        section = payload.get(period, {})
        for index, valid in enumerate(section.get("time", [])):
            values = {
                key: rows[index]
                for key, rows in section.items()
                if key != "time" and isinstance(rows, list) and index < len(rows)
            }
            records.append({
                "location_id": location.id,
                "provider": "Open-Meteo",
                "product": "Historical Weather API · Best Match",
                "category": "reanalysis",
                "period": period,
                "source_key": "best_match",
                "latitude": payload.get("latitude", location.latitude),
                "longitude": payload.get("longitude", location.longitude),
                "timezone": timezone,
                "retrieved_at": retrieved_at,
                "issued_at": None,
                "valid_at": _to_utc(valid, timezone),
                "quality_status": "good",
                "data_json": values,
            })
    if not records:
        return 0
    conflict_columns = ["location_id", "provider", "category", "period", "valid_at", "source_key"]
    dialect = db.bind.dialect.name if db.bind else ""
    insert = sqlite_insert if dialect == "sqlite" else pg_insert
    result = db.execute(insert(WeatherRecord).values(records).on_conflict_do_nothing(index_elements=conflict_columns))
    return result.rowcount or 0


def list_weather_records(
    db: Session,
    location_id: str,
    start_at: datetime,
    end_at: datetime,
    *,
    category: str = "reanalysis",
) -> list[WeatherRecord]:
    return list(db.scalars(
        select(WeatherRecord)
        .where(
            WeatherRecord.location_id == location_id,
            WeatherRecord.category == category,
            WeatherRecord.valid_at >= start_at,
            WeatherRecord.valid_at < end_at,
        )
        .order_by(WeatherRecord.valid_at)
    ))


def prune_weather_records(db: Session, now: datetime | None = None) -> tuple[int, int]:
    """Limit retained forecast snapshots while keeping five years of reanalysis."""
    from datetime import timedelta

    current = now or datetime.now(UTC)
    forecast_cutoff = current - timedelta(days=180)
    history_cutoff = current - timedelta(days=365 * 5)
    forecast_result = db.execute(
        delete(WeatherRecord).where(
            WeatherRecord.category.in_(["forecast", "forecast_daily", "modelled_current"]),
            WeatherRecord.retrieved_at < forecast_cutoff,
        )
    )
    history_result = db.execute(
        delete(WeatherRecord).where(
            WeatherRecord.category == "reanalysis",
            WeatherRecord.valid_at < history_cutoff,
        )
    )
    return forecast_result.rowcount or 0, history_result.rowcount or 0


def persist_station_observations(
    db: Session,
    location: Location,
    observations: list[dict],
    retrieved_at: datetime,
) -> int:
    if not observations:
        return 0
    records = []
    for station in observations:
        observation_time = station["observation_time"]
        source_key = f"{station['station_id']}:{int(observation_time.timestamp())}"
        records.append({
            "location_id": location.id,
            "provider": "Aviation Weather Center",
            "product": "METAR/SPECI",
            "category": "airport_observation",
            "period": "station",
            "source_key": source_key,
            "latitude": station["latitude"],
            "longitude": station["longitude"],
            "timezone": location.timezone,
            "retrieved_at": retrieved_at,
            "issued_at": None,
            "valid_at": observation_time,
            "quality_status": "good",
            "data_json": {
                **station,
                "observation_time": observation_time.isoformat(),
            },
        })
    conflict_columns = ["location_id", "provider", "category", "period", "valid_at", "source_key"]
    dialect = db.bind.dialect.name if db.bind else ""
    insert = sqlite_insert if dialect == "sqlite" else pg_insert
    result = db.execute(insert(WeatherRecord).values(records).on_conflict_do_nothing(index_elements=conflict_columns))
    return result.rowcount or 0


def persist_forecast_current(
    db: Session,
    location: Location,
    payload: dict,
    retrieved_at: datetime,
) -> None:
    current = payload.get("current") or {}
    valid_time = current.get("time")
    if not valid_time:
        return
    timezone = payload.get("timezone") or location.timezone
    issued_at = retrieved_at.astimezone(UTC)
    statement_values = {
        "location_id": location.id,
        "provider": "Open-Meteo",
        "product": "Forecast API · Best Match",
        "category": "modelled_current",
        "period": "current",
        "source_key": issued_at.isoformat(timespec="minutes"),
        "latitude": payload.get("latitude", location.latitude),
        "longitude": payload.get("longitude", location.longitude),
        "timezone": timezone,
        "retrieved_at": retrieved_at,
        "issued_at": issued_at,
        "valid_at": _to_utc(valid_time, timezone),
        "quality_status": "good",
        "data_json": {key: value for key, value in current.items() if key != "time"},
    }
    conflict_columns = ["location_id", "provider", "category", "period", "valid_at", "source_key"]
    dialect = db.bind.dialect.name if db.bind else ""
    insert = sqlite_insert if dialect == "sqlite" else pg_insert
    db.execute(insert(WeatherRecord).values(statement_values).on_conflict_do_nothing(index_elements=conflict_columns))

