# Weather Intelligence

A personal weather dashboard built with Flutter and a Python API. Flutter is the shared presentation layer for web and future mobile clients; FastAPI is the independent provider and data layer.

## Current delivery

Phases 1–5 foundations are in place:

- Responsive Flutter dashboard shell with desktop navigation and mobile navigation.
- Flutter HTTP client with bounded requests and readable network errors.
- FastAPI app with CORS configuration, root metadata, and a database-aware health endpoint.
- SQLAlchemy database session configured by `DATABASE_URL`.
- Alembic migration for the initial saved-location table.
- Local SQLite default and Supabase-compatible PostgreSQL URL support.
- Saved-location list, create, update, primary-selection, and soft-delete API.
- Address search through the Open-Meteo Geocoding API with six-hour process-local caching.
- Coordinate validation and IANA timezone resolution from Open-Meteo's coordinate response.
- Responsive location management screen with address search, coordinate entry, and map marker selection.
- Open-Meteo current model estimates, hourly outlook, and 7-day forecast through a provider adapter.
- Ten-minute in-process weather cache, with source, retrieval time, timezone, and modelled-data provenance in the API response.
- Dashboard weather summaries and forecasts with visible provider/license attribution.
- Historical reanalysis retrieval and persistent hourly/daily record storage, kept distinct from observations.
- Idempotent current/forecast snapshot persistence and a GitHub Actions collection workflow.
- Historical date selection, yesterday's report, hourly temperature chart, and reanalysis provenance in the Flutter app.
- Side-by-side historical date comparison for daily min/max temperature and precipitation.
- Worldwide nearby METAR/SPECI discovery through Aviation Weather Center's documented bounding-box API.
- Station ranking by distance, report age, completeness, and elevation difference, with raw report and station metadata.
- Side-by-side Open-Meteo model and nearest-station comparison, with unit normalization and a clear warning that it is not an accuracy score.
- Render Blueprint for the API and Flutter web app, with direct Git deployments from `master`.

NiMet, Google Weather, IBM, and Met Office adapters, notifications, advanced forecast analytics, and live deployment are not implemented yet. NiMet's optional API key setting is available, but no provider is enabled until access and terms are confirmed. The templates need account-specific secrets and configuration before deployment.

## Architecture

```text
Flutter Web / future Flutter mobile
              | HTTPS JSON API
              v
            FastAPI
              |
      SQLAlchemy + Alembic
        /             \
  SQLite local     Supabase PostgreSQL
```

## Requirements

- Flutter SDK (Dart 3.6 or newer)
- Python 3.12 or newer
- A PostgreSQL URL for Supabase deployment, or SQLite for local development

## Local setup

Copy `.env.example` to `.env` at the repository root. The default database is local SQLite. For Supabase, set `DATABASE_URL` to the project's PostgreSQL connection string; keep credentials server-side and out of Flutter configuration.

### Backend

```sh
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt
alembic upgrade head
uvicorn app.main:app --reload
```

The API is available at `http://localhost:8000`. Check `http://localhost:8000/api/v1/health` to verify both the API and database connection. The interactive API reference is at `/docs`.

Location endpoints are under `/api/v1/locations`: `GET` and `POST` on the collection, `GET /search?query=...` for submitted place searches, `PATCH /{id}` for edits, and `DELETE /{id}` for soft removal.

Weather endpoints include `/api/v1/weather?location_id=...`, `/api/v1/weather/history?location_id=...&start_date=YYYY-MM-DD&end_date=YYYY-MM-DD`, and `/api/v1/weather/yesterday?location_id=...`. Historical queries are limited to 31 days per request.

Nearby station reports are available from `/api/v1/stations/nearby?location_id=...`. The API returns the best-ranked recent report and its suitability reasons; every result is clearly identified as an airport observation.

### Flutter web

```sh
cd frontend/flutter_app
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8000/api/v1
```

To build for GitHub Pages or another static host, pass its API endpoint with `--dart-define=API_BASE_URL=https://your-api.example/api/v1`. The API must allow the deployed web origin in `CORS_ORIGINS`.

## Configuration

See `.env.example`. `DATABASE_URL` selects the backend database. `DEFAULT_TIMEZONE` defaults to `Africa/Lagos`; saved locations store their own IANA timezone. `CORS_ORIGINS` is a comma-separated allowlist.

The Flutter API base URL is a public endpoint, not a secret. Never place database credentials or provider keys in Flutter code or `--dart-define` values.

For GitHub Actions collection, add the Supabase connection string as the repository secret `DATABASE_URL`. PostgreSQL URLs using `postgres://` or `postgresql://` are adapted to psycopg 3 automatically. The collector retains forecast snapshots for 180 days and reanalysis for five years to bound free database growth.

## Database changes

Create reviewed Alembic revisions from `backend/` and apply them with `alembic upgrade head`. Do not treat manually created production tables as the only schema definition.

### Import local data into an empty Supabase database

After the deployed API has applied its migrations, run this once from the repository root:

```sh
backend/.venv/bin/python backend/scripts/import_local_data.py
```

The script prompts for the Supabase Session pooler URI without echoing it. It copies the local `backend/weather.db` locations, solar setup, and weather records, but stops if the remote database already contains locations or weather history. It may replace the untouched default solar setup that the API creates on its first request. The script never stores the connection string in the repository.

## Render deployment

The `render.yaml` Blueprint deploys both the FastAPI service and the Flutter web app directly from GitHub. In Render, create a Blueprint and select this repository. Render will prompt for the values marked `sync: false`:

- API `DATABASE_URL`: the Supabase PostgreSQL connection string. Keep it in Render; do not put it in Flutter or commit it.
- API `CORS_ORIGINS`: the exact public URL of the Render Flutter site, such as `https://kilosun-web.onrender.com`.
- Web `API_BASE_URL`: the API's public base URL without `/api/v1`, such as `https://weather-intelligence-api.onrender.com`.

The API start command runs Alembic migrations before starting FastAPI. Both services deploy on commits to `master`; merging a pull request into `master` therefore triggers deployment without GitHub Actions. A Flutter build downloads the stable Flutter SDK during the Render build.

## Free-tier deployment intent

- Supabase PostgreSQL Free: persistent database, subject to storage and inactivity limits.
- Render Free: static Flutter site plus API hosting; the API may sleep and have a cold start.
- GitHub Actions: scheduled ingestion, subject to scheduling delays and quotas.
- GitHub Actions collection and GitHub Pages deployment workflows remain available but are not required for Render deployment.
- Open-Meteo: mandatory starting weather provider, with attribution and its published usage limits.
- Aviation Weather Center: worldwide METAR/SPECI access; responses are cached briefly and requests remain scoped to a 250 km box.

Do not configure paid fallback services or automatic upgrades. This project does not promise 24/7 availability or exact-time notifications on free tiers. Do not deploy location preferences or notification tokens publicly without adding access control.

Map tiles use the public OpenStreetMap raster endpoint with visible attribution. Its community tile servers have a usage policy and are not an unlimited production map service; review the policy and change tile host if usage grows.

## Roadmap

1. Foundation (this delivery)
2. Location search, coordinates, map and persistence
3. Open-Meteo weather integration and provenance
4. Historical storage and scheduled collection
5. METAR stations and provider comparison
6. Alerts and notifications
7. Historical analytics
8. Free-tier deployment templates and operational documentation
9. Native mobile readiness

