from datetime import UTC, date, datetime

from app.services import history_service


def test_history_api_persists_reanalysis_records(client, monkeypatch):
    location = client.post(
        "/api/v1/locations",
        json={
            "name": "Lagos",
            "latitude": 6.5244,
            "longitude": 3.3792,
            "timezone": "Africa/Lagos",
        },
    ).json()
    calls = 0

    async def fake_history(latitude, longitude, timezone, start_date, end_date):
        nonlocal calls
        calls += 1
        assert start_date == date(2026, 11, 1)
        assert end_date == date(2026, 11, 1)
        return {
            "retrieved_at": datetime(2026, 11, 8, 10, tzinfo=UTC),
            "data": {
                "latitude": latitude,
                "longitude": longitude,
                "timezone": timezone,
                "hourly": {
                    "time": ["2026-11-01T00:00", "2026-11-01T01:00"],
                    "temperature_2m": [26.0, 25.5],
                    "precipitation": [0.0, 0.2],
                },
                "daily": {
                    "time": ["2026-11-01"],
                    "temperature_2m_min": [24.0],
                    "temperature_2m_max": [31.0],
                },
            },
        }

    monkeypatch.setattr(history_service.open_meteo_archive, "get_historical_weather", fake_history)
    url = "/api/v1/weather/history?location_id={}&start_date=2026-11-01&end_date=2026-11-01".format(location["id"])
    first = client.get(url)
    second = client.get(url)
    assert first.status_code == 200
    assert second.status_code == 200
    assert first.json()["provenance"]["category"] == "reanalysis"
    assert "not a direct station observation" in first.json()["provenance"]["classification"]
    assert len(first.json()["records"]) == 3
    assert calls == 1


def test_history_limits_ranges_to_31_days(client):
    location = client.post(
        "/api/v1/locations",
        json={
            "name": "Lagos",
            "latitude": 6.5244,
            "longitude": 3.3792,
            "timezone": "Africa/Lagos",
        },
    ).json()
    response = client.get(
        "/api/v1/weather/history",
        params={
            "location_id": location["id"],
            "start_date": "2026-01-01",
            "end_date": "2026-02-02",
        },
    )
    assert response.status_code == 422
