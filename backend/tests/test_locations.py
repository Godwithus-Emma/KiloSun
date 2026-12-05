from app.api.v1 import locations as location_routes


def test_location_crud_and_primary_selection(client):
    first = client.post(
        "/api/v1/locations",
        json={
            "name": "Lagos",
            "latitude": 6.5244,
            "longitude": 3.3792,
            "timezone": "Africa/Lagos",
        },
    )
    assert first.status_code == 201
    lagos = first.json()
    assert lagos["timezone"] == "Africa/Lagos"
    assert lagos["is_primary"] is True

    second = client.post(
        "/api/v1/locations",
        json={
            "name": "Accra",
            "latitude": 5.6037,
            "longitude": -0.187,
            "timezone": "Africa/Accra",
        },
    )
    assert second.status_code == 201
    assert second.json()["is_primary"] is False

    chosen = client.patch(f"/api/v1/locations/{second.json()['id']}", json={"is_primary": True})
    assert chosen.status_code == 200
    locations = client.get("/api/v1/locations").json()
    primary = [location for location in locations if location["is_primary"]]
    assert [location["name"] for location in primary] == ["Accra"]

    removed = client.delete(f"/api/v1/locations/{lagos['id']}")
    assert removed.status_code == 204
    assert [item["name"] for item in client.get("/api/v1/locations").json()] == ["Accra"]


def test_invalid_coordinates_are_rejected(client):
    response = client.post(
        "/api/v1/locations",
        json={"name": "Outside Earth", "latitude": 91, "longitude": 3},
    )
    assert response.status_code == 422


def test_search_uses_geocoding_adapter(client, monkeypatch):
    async def fake_search(query):
        assert query == "Lagos"
        return [{
            "name": "Lagos",
            "latitude": 6.45,
            "longitude": 3.39,
            "country": "Nigeria",
            "country_code": "NG",
            "admin1": "Lagos",
            "timezone": "Africa/Lagos",
            "elevation": 12.0,
        }]

    monkeypatch.setattr(location_routes, "search_locations", fake_search)
    response = client.get("/api/v1/locations/search", params={"query": "Lagos"})
    assert response.status_code == 200
    assert response.json()[0]["timezone"] == "Africa/Lagos"


def test_coordinate_entry_resolves_timezone(client, monkeypatch):
    async def fake_timezone(latitude, longitude):
        assert latitude == 6.5
        assert longitude == 3.4
        return "Africa/Lagos"

    monkeypatch.setattr(location_routes.open_meteo_provider, "resolve_timezone", fake_timezone)
    response = client.post(
        "/api/v1/locations",
        json={"name": "Manual pin", "latitude": 6.5, "longitude": 3.4},
    )
    assert response.status_code == 201
    assert response.json()["timezone"] == "Africa/Lagos"

