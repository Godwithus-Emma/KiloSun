import time
from typing import Any

import httpx

from app.schemas.location import GeocodingResult

GEOCODING_URL = "https://geocoding-api.open-meteo.com/v1/search"
_cache: dict[str, tuple[float, list[GeocodingResult]]] = {}
_CACHE_TTL_SECONDS = 6 * 60 * 60


async def search_locations(query: str) -> list[GeocodingResult]:
    normalized = " ".join(query.split()).casefold()
    cached = _cache.get(normalized)
    now = time.monotonic()
    if cached and now - cached[0] < _CACHE_TTL_SECONDS:
        return cached[1]

    async with httpx.AsyncClient(timeout=httpx.Timeout(8.0, connect=4.0)) as client:
        response = await client.get(
            GEOCODING_URL,
            params={"name": query.strip(), "count": 8, "language": "en", "format": "json"},
        )
    response.raise_for_status()
    payload: dict[str, Any] = response.json()
    if payload.get("error"):
        raise ValueError(str(payload.get("reason", "Geocoding request was rejected")))

    results = [
        GeocodingResult(
            name=item["name"],
            latitude=item["latitude"],
            longitude=item["longitude"],
            country=item.get("country"),
            country_code=item.get("country_code"),
            admin1=item.get("admin1"),
            timezone=item.get("timezone") or "UTC",
            elevation=item.get("elevation"),
        )
        for item in payload.get("results", [])
        if isinstance(item, dict) and "latitude" in item and "longitude" in item and "name" in item
    ]
    _cache[normalized] = (now, results)
    return results

