from datetime import UTC, datetime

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

    async def fake_forecast(latitude, longitude, timezone):
        assert timezone == "Africa/Lagos"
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


def test_weather_returns_404_for_unknown_location(client):
    response = client.get(
        "/api/v1/weather",
        params={"location_id": "00000000-0000-0000-0000-000000000000"},
    )
    assert response.status_code == 404

