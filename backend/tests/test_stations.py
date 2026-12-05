from datetime import UTC, datetime, timedelta

from app.providers.awc_metar import normalize_and_rank


def test_station_suitability_prefers_recent_complete_report():
    now = datetime(2026, 12, 4, 12, tzinfo=UTC)
    reports = [
        {
            "icaoId": "NEAR",
            "metarType": "METAR",
            "lat": 6.53,
            "lon": 3.38,
            "obsTime": int((now - timedelta(hours=5)).timestamp()),
            "temp": 30.0,
        },
        {
            "icaoId": "FRESH",
            "metarType": "SPECI",
            "lat": 6.8,
            "lon": 3.5,
            "obsTime": int((now - timedelta(minutes=15)).timestamp()),
            "temp": 30.0,
            "dewp": 24.0,
            "wspd": 7,
            "visib": 10,
            "clouds": [{"cover": "SCT", "base": 1800}],
        },
        {
            "icaoId": "SYNOP",
            "metarType": "SYNOP",
            "lat": 6.5,
            "lon": 3.4,
            "obsTime": int((now - timedelta(minutes=5)).timestamp()),
            "temp": 30.0,
        },
    ]
    ranked = normalize_and_rank(reports, 6.5, 3.4, None, now=now)
    assert [item["station_id"] for item in ranked] == ["FRESH", "NEAR"]
    assert ranked[0]["station_type"] == "SPECI"
    assert ranked[0]["selection_reasons"]


def test_nearby_station_api_presents_airport_observation(client, monkeypatch):
    location = client.post(
        "/api/v1/locations",
        json={
            "name": "Lagos",
            "latitude": 6.5244,
            "longitude": 3.3792,
            "timezone": "Africa/Lagos",
        },
    ).json()

    async def fake_reports(latitude, longitude):
        return [{
            "icaoId": "DNMM",
            "metarType": "METAR",
            "lat": 6.5774,
            "lon": 3.3212,
            "elev": 41,
            "name": "Lagos/Murtala Muhammed International",
            "obsTime": int(datetime.now(UTC).timestamp()),
            "temp": 30.0,
            "dewp": 25.0,
            "wdir": 240,
            "wspd": 5,
            "wgst": 9,
            "visib": 6.0,
            "altim": 1013.2,
            "slp": 1011.8,
            "clouds": [],
            "rawOb": "DNMM METAR sample",
        }]

    from app.services import station_service

    monkeypatch.setattr(station_service, "get_metars_near", fake_reports)
    response = client.get("/api/v1/stations/nearby", params={"location_id": location["id"]})
    assert response.status_code == 200
    body = response.json()
    assert body["selected_station_id"] == "DNMM"
    assert body["observations"][0]["station_type"] == "METAR"
    assert body["observations"][0]["raw_metar"] == "DNMM METAR sample"
