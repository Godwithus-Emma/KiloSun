import math
import time
from datetime import UTC, datetime
from typing import Any

import httpx

METAR_URL = "https://aviationweather.gov/api/data/metar"
_CACHE_TTL_SECONDS = 300
_cache: dict[tuple[float, float], tuple[float, list[dict[str, Any]]]] = {}
_USER_AGENT = "KiloSun-WeatherIntelligence/0.1 (personal non-commercial weather dashboard)"


def _bbox(latitude: float, longitude: float, radius_km: float = 250) -> str:
    latitude_delta = radius_km / 111.0
    longitude_delta = min(180.0, radius_km / max(20.0, 111.0 * math.cos(math.radians(latitude))))
    south = max(-90.0, latitude - latitude_delta)
    north = min(90.0, latitude + latitude_delta)
    west = max(-180.0, longitude - longitude_delta)
    east = min(180.0, longitude + longitude_delta)
    return f"{south:.3f},{west:.3f},{north:.3f},{east:.3f}"


async def get_metars_near(latitude: float, longitude: float) -> list[dict[str, Any]]:
    key = (round(latitude, 2), round(longitude, 2))
    now = time.monotonic()
    if (cached := _cache.get(key)) and now - cached[0] < _CACHE_TTL_SECONDS:
        return cached[1]
    async with httpx.AsyncClient(
        timeout=httpx.Timeout(12.0, connect=5.0),
        headers={"User-Agent": _USER_AGENT},
    ) as client:
        response = await client.get(
            METAR_URL,
            params={"bbox": _bbox(latitude, longitude), "format": "json", "hours": 6},
        )
    if response.status_code == 204:
        _cache[key] = (now, [])
        return []
    response.raise_for_status()
    payload = response.json()
    if not isinstance(payload, list):
        raise ValueError("Aviation Weather Center returned an invalid METAR response")
    results = [item for item in payload if isinstance(item, dict)]
    _cache[key] = (now, results)
    return results


def haversine_km(latitude_a: float, longitude_a: float, latitude_b: float, longitude_b: float) -> float:
    radius = 6371.0088
    lat_a, lat_b = math.radians(latitude_a), math.radians(latitude_b)
    delta_lat = math.radians(latitude_b - latitude_a)
    delta_lon = math.radians(longitude_b - longitude_a)
    hav = math.sin(delta_lat / 2) ** 2 + math.cos(lat_a) * math.cos(lat_b) * math.sin(delta_lon / 2) ** 2
    return 2 * radius * math.asin(math.sqrt(hav))


def normalize_and_rank(
    reports: list[dict[str, Any]],
    latitude: float,
    longitude: float,
    elevation_m: float | None,
    *,
    now: datetime | None = None,
) -> list[dict[str, Any]]:
    current = now or datetime.now(UTC)
    ranked: list[dict[str, Any]] = []
    for report in reports:
        try:
            station_id = str(report["icaoId"])
            report_type = str(report.get("metarType") or "METAR")
            if report_type not in {"METAR", "SPECI"}:
                continue
            station_lat = float(report["lat"])
            station_lon = float(report["lon"])
            obs_time = datetime.fromtimestamp(int(report["obsTime"]), UTC)
        except (KeyError, TypeError, ValueError, OverflowError):
            continue
        distance = haversine_km(latitude, longitude, station_lat, station_lon)
        age_minutes = max(0, int((current - obs_time).total_seconds() / 60))
        if distance > 260 or age_minutes > 6 * 60:
            continue
        temp = report.get("temp")
        dewpoint = report.get("dewp")
        wind_speed = report.get("wspd")
        visibility = report.get("visib")
        cloud_layers = report.get("clouds") or []
        present = sum(value is not None for value in (temp, dewpoint, wind_speed, visibility))
        if cloud_layers:
            present += 1
        completeness = present / 5
        elev = report.get("elev")
        elevation_delta = abs(float(elev) - elevation_m) if elev is not None and elevation_m is not None else None
        score = distance * 0.45 + age_minutes / 60 * 12 + (1 - completeness) * 25
        reasons = [f"{distance:.1f} km from the selected location", f"report age {age_minutes} minutes", f"{present}/5 core fields present"]
        if elevation_delta is not None:
            score += min(elevation_delta / 100, 20)
            reasons.append(f"elevation differs by {elevation_delta:.0f} m")
        ranked.append({
            "station_id": station_id,
            "station_name": report.get("name"),
            "station_type": report.get("metarType") or "METAR",
            "latitude": station_lat,
            "longitude": station_lon,
            "elevation_m": elev,
            "distance_km": round(distance, 1),
            "observation_time": obs_time,
            "age_minutes": age_minutes,
            "temperature_c": temp,
            "dewpoint_c": dewpoint,
            "wind_direction_degrees": report.get("wdir"),
            "wind_speed_kt": wind_speed,
            "wind_gust_kt": report.get("wgst"),
            "visibility_sm": visibility,
            "altimeter_hpa": report.get("altim"),
            "sea_level_pressure_hpa": report.get("slp"),
            "cloud_layers": cloud_layers,
            "raw_metar": report.get("rawOb") or "",
            "suitability_score": round(score, 2),
            "selection_reasons": reasons,
        })
    return sorted(ranked, key=lambda station: station["suitability_score"])
