def test_solar_system_defaults_and_saves_setup(client):
    initial = client.get("/api/v1/solar-system")
    assert initial.status_code == 200
    assert initial.json()["panel_count"] == 8
    assert initial.json()["peak_harvest_watts"] is None

    saved = client.put(
        "/api/v1/solar-system",
        json={
            "name": "Home",
            "panel_count": 12,
            "panel_watts": 550,
            "peak_harvest_watts": 1400,
            "inverter_kw": 5,
            "battery_kwh": 10,
            "panel_tilt": 12,
            "panel_azimuth": -10,
        },
    )
    assert saved.status_code == 200
    assert saved.json()["panel_count"] == 12
    assert saved.json()["peak_harvest_watts"] == 1400
    assert client.get("/api/v1/solar-system").json()["battery_kwh"] == 10


def test_solar_system_rejects_invalid_equipment_values(client):
    response = client.put("/api/v1/solar-system", json={"panel_count": 0})
    assert response.status_code == 422
