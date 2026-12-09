from datetime import UTC, datetime

import httpx

from app.services import weather_service


def test_weather_snapshot_labels_model_data_and_normalizes_series(client, monkeypatch):
    created = client.post(
        "/api/v1/locations",
        json={
            "name": "Lagos",
            "latitude": 6.5244,
            "longitude": 3.3792,
            "timezone": "Africa/Lagos",
        },
    ).json()

    async def fake_forecast(latitude, longitude, timezone, panel_tilt=10, panel_azimuth=0):
        assert timezone == "Africa/Lagos"
        assert panel_tilt == 10
        assert panel_azimuth == 0
        return {
            "data": {
                "latitude": latitude,
                "longitude": longitude,
                "timezone": timezone,
                "current": {"temperature_2m": 30.1, "weather_code": 2},
                "hourly": {
                    "time": ["2026-12-04T12:00", "2026-12-04T13:00"],
                    "temperature_2m": [30.1, 31.0],
                    "precipitation_probability": [10, 15],
                },
                "daily": {
                    "time": ["2026-12-04"],
                    "temperature_2m_min": [25.0],
                    "temperature_2m_max": [32.0],
                    "shortwave_radiation_sum": [18.0],
                },
            },
            "retrieved_at": datetime.now(UTC),
        }

    monkeypatch.setattr(weather_service.open_meteo_provider, "get_forecast", fake_forecast)
    response = client.get("/api/v1/weather", params={"location_id": created["id"]})
    assert response.status_code == 200
    body = response.json()
    assert body["provenance"]["category"] == "modelled_current_weather_and_forecast"
    assert "not station observations" in body["provenance"]["classification"]
    assert body["hourly"][1]["temperature_2m"] == 31.0
    assert body["daily"][0]["temperature_2m_max"] == 32.0
    assert body["daily"][0]["shortwave_radiation_sum"] == 18.0


def test_weather_returns_404_for_unknown_location(client):
    response = client.get(
        "/api/v1/weather",
        params={"location_id": "00000000-0000-0000-0000-000000000000"},
    )
    assert response.status_code == 404


def test_weather_uses_saved_forecast_when_open_meteo_is_unreachable(client, monkeypatch):
    created = client.post(
        "/api/v1/locations",
        json={
            "name": "Lagos",
            "latitude": 6.5244,
            "longitude": 3.3792,
            "timezone": "Africa/Lagos",
        },
    ).json()

    async def good_forecast(latitude, longitude, timezone, panel_tilt=10, panel_azimuth=0):
        return {
            "data": {
                "latitude": latitude,
                "longitude": longitude,
                "timezone": timezone,
                "current": {"time": "2026-12-08T12:00", "temperature_2m": 30, "weather_code": 1},
                "hourly": {
                    "time": ["2026-12-08T12:00", "2026-12-08T13:00"],
                    "temperature_2m": [30, 31],
                    "global_tilted_irradiance": [400, 500],
                },
                "daily": {
                    "time": ["2026-12-08"],
                    "temperature_2m_min": [25],
                    "temperature_2m_max": [32],
                    "shortwave_radiation_sum": [18],
                },
            },
            "retrieved_at": datetime.now(UTC),
        }

    monkeypatch.setattr(weather_service.open_meteo_provider, "get_forecast", good_forecast)
    first = client.get("/api/v1/weather", params={"location_id": created["id"]})
    assert first.status_code == 200

    async def unavailable(*args, **kwargs):
        raise httpx.ConnectError("DNS lookup failed")

    monkeypatch.setattr(weather_service.open_meteo_provider, "get_forecast", unavailable)
    fallback = client.get("/api/v1/weather", params={"location_id": created["id"]})
    assert fallback.status_code == 200
    assert fallback.json()["provider_status"]["status"] == "stale"
    assert fallback.json()["hourly"][0]["global_tilted_irradiance"] == 400

