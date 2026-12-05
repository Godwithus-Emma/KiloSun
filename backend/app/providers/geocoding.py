import time
from typing import Any

import httpx

from app.schemas.location import GeocodingResult

PHOTON_URL = "https://photon.komoot.io"
OPEN_METEO_GEOCODING_URL = "https://geocoding-api.open-meteo.com/v1/search"
_cache: dict[str, tuple[float, list[GeocodingResult]]] = {}
_CACHE_TTL_SECONDS = 6 * 60 * 60


def _photon_result(feature: dict[str, Any]) -> GeocodingResult | None:
    properties = feature.get("properties")
    geometry = feature.get("geometry")
    coordinates = geometry.get("coordinates") if isinstance(geometry, dict) else None
    if not isinstance(properties, dict) or not isinstance(coordinates, list) or len(coordinates) < 2:
        return None

    try:
        longitude, latitude = float(coordinates[0]), float(coordinates[1])
    except (TypeError, ValueError):
        return None

    street = properties.get("street")
    house_number = properties.get("housenumber")
    street_address = " ".join(
        part for part in (str(house_number).strip() if house_number else "", str(street).strip() if street else "")
        if part
    )
    city = properties.get("city") or properties.get("locality") or properties.get("district")
    name = properties.get("name") or street_address or city or properties.get("state") or properties.get("country")
    if not isinstance(name, str) or not name.strip():
        return None

    label_parts = [
        name.strip(),
        street_address,
        city,
        properties.get("state"),
        properties.get("country"),
        properties.get("postcode"),
    ]
    label = ", ".join(dict.fromkeys(
        part.strip() for part in label_parts if isinstance(part, str) and part.strip()
    ))
    return GeocodingResult(
        name=name.strip(),
        label=label,
        latitude=latitude,
        longitude=longitude,
        country=properties.get("country"),
        country_code=properties.get("countrycode"),
        admin1=properties.get("state"),
        city=city,
        street=street,
        housenumber=house_number,
        postcode=properties.get("postcode"),
    )


async def search_locations(query: str) -> list[GeocodingResult]:
    normalized = " ".join(query.split()).casefold()
    cache_key = f"search:{normalized}"
    cached = _cache.get(cache_key)
    now = time.monotonic()
    if cached and now - cached[0] < _CACHE_TTL_SECONDS:
        return cached[1]

    async with httpx.AsyncClient(
        timeout=httpx.Timeout(8.0, connect=4.0),
        headers={"User-Agent": "KiloSunWeather/0.1 (location search)"},
    ) as client:
        try:
            response = await client.get(
                f"{PHOTON_URL}/api",
                params={"q": query.strip(), "limit": 8, "lang": "en"},
            )
            response.raise_for_status()
            payload = response.json()
        except httpx.HTTPError:
            payload = {}

        results = [
            result
            for feature in payload.get("features", [])
            if isinstance(feature, dict)
            if (result := _photon_result(feature)) is not None
        ]

        # Open-Meteo remains a useful city and postal-code fallback when Photon
        # has no match; it does not index street addresses.
        if not results:
            response = await client.get(
                OPEN_METEO_GEOCODING_URL,
                params={"name": query.strip(), "count": 8, "language": "en", "format": "json"},
            )
            response.raise_for_status()
            fallback = response.json()
            if fallback.get("error"):
                raise ValueError(str(fallback.get("reason", "Geocoding request was rejected")))
            results = [
                GeocodingResult(
                    name=item["name"],
                    label=", ".join(part for part in (item["name"], item.get("admin1"), item.get("country")) if part),
                    latitude=item["latitude"],
                    longitude=item["longitude"],
                    country=item.get("country"),
                    country_code=item.get("country_code"),
                    admin1=item.get("admin1"),
                    city=item.get("name"),
                    timezone=item.get("timezone") or None,
                    elevation=item.get("elevation"),
                )
                for item in fallback.get("results", [])
                if isinstance(item, dict) and "latitude" in item and "longitude" in item and "name" in item
            ]

    _cache[cache_key] = (now, results)
    return results


async def reverse_location(latitude: float, longitude: float) -> GeocodingResult | None:
    cache_key = f"reverse:{round(latitude, 5)}:{round(longitude, 5)}"
    cached = _cache.get(cache_key)
    now = time.monotonic()
    if cached and now - cached[0] < _CACHE_TTL_SECONDS:
        return cached[1][0] if cached[1] else None

    async with httpx.AsyncClient(
        timeout=httpx.Timeout(8.0, connect=4.0),
        headers={"User-Agent": "KiloSunWeather/0.1 (location search)"},
    ) as client:
        response = await client.get(
            f"{PHOTON_URL}/reverse",
            params={"lat": latitude, "lon": longitude, "lang": "en"},
        )
    response.raise_for_status()
    payload = response.json()
    features = payload.get("features", [])
    result = _photon_result(features[0]) if features and isinstance(features[0], dict) else None
    _cache[cache_key] = (now, [result] if result else [])
    return result
