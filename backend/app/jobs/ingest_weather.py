import asyncio
import logging
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import httpx
from sqlalchemy import select

from app.database.session import SessionLocal
from app.models import Location
from app.providers.open_meteo import open_meteo_provider
from app.providers.open_meteo_archive import open_meteo_archive
from app.repositories.weather_repository import (
    persist_forecast_current,
    persist_forecast_snapshot,
    persist_historical_archive,
    prune_weather_records,
)

logger = logging.getLogger(__name__)


async def run_ingestion() -> None:
    with SessionLocal() as db:
        locations = list(db.scalars(select(Location).where(Location.is_active.is_(True))))
        if not locations:
            logger.info("Ingestion skipped: no active locations are saved")
            return
        for location in locations:
            try:
                snapshot = await open_meteo_provider.get_forecast(
                    location.latitude, location.longitude, location.timezone
                )
                persist_forecast_snapshot(db, location, snapshot["data"], snapshot["retrieved_at"])
                persist_forecast_current(db, location, snapshot["data"], snapshot["retrieved_at"])
                db.commit()
                logger.info("Saved current and forecast records for %s", location.id)
            except (httpx.HTTPError, ValueError, KeyError, TypeError):
                db.rollback()
                logger.exception("Forecast ingestion failed for %s", location.id)

            yesterday = datetime.now(ZoneInfo(location.timezone)).date() - timedelta(days=1)
            try:
                archive = await open_meteo_archive.get_historical_weather(
                    location.latitude,
                    location.longitude,
                    location.timezone,
                    yesterday,
                    yesterday,
                )
                persist_historical_archive(db, location, archive["data"], archive["retrieved_at"])
                db.commit()
                logger.info("Saved yesterday's reanalysis records for %s", location.id)
            except (httpx.HTTPError, ValueError, KeyError, TypeError):
                db.rollback()
                logger.exception("Historical ingestion failed for %s", location.id)

        removed_forecasts, removed_history = prune_weather_records(db)
        db.commit()
        logger.info(
            "Retention cleanup removed %d old forecasts and %d old reanalysis points",
            removed_forecasts,
            removed_history,
        )


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    asyncio.run(run_ingestion())


if __name__ == "__main__":
    main()
