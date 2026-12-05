# Deployment

The repository contains deployment templates; creating service instances, secrets, and custom domains is an account-owner step.

## Supabase PostgreSQL

Create a Supabase project and use its PostgreSQL connection string as `DATABASE_URL` in Render and as a GitHub repository secret for collection workflows. Prefer the session pooler URL when the host's network cannot reach Supabase's direct IPv6 endpoint. Keep credentials in the hosting secret store. The Render start command applies Alembic migrations before starting FastAPI.

The health check at `/api/v1/health` verifies the database. Do not configure a public Flutter app with the database connection string.

## Render API

Create a Blueprint from `render.yaml`, link its production branch to `master`, then set `DATABASE_URL` and `CORS_ORIGINS`. Render will create a temporary API service preview when a pull request targets `master` and remove it after merge or close. The backend detects Render's `IS_PULL_REQUEST=true` and forces Alembic and API requests to use local SQLite, even if the preview inherits production environment variables. This keeps preview writes out of Supabase. `CORS_ORIGINS` is a comma-separated list of exact frontend origins, for example the GitHub Pages origin. The free service may sleep and has no availability guarantee. The API does not store durable data on its local filesystem.

## GitHub Pages web app

Enable GitHub Pages with GitHub Actions as the build source. Add the repository variable `API_BASE_URL` containing the HTTPS origin of the Render service without `/api/v1`. Pull requests targeting `master` build the Flutter app and generate the Render API preview; they do not publish unmerged frontend code to the live Pages site. A push to `master` deploys the Flutter app to Pages. The workflow derives a repository subpath base href and builds the API path into the app. The API must list the resulting Pages origin in its CORS allowlist.

The Flutter bundle contains only the public API URL. Never place database, NiMet, Firebase, or other private credentials in a GitHub Actions variable that is compiled into Flutter.

## Scheduled ingestion

The `Collect weather data` workflow runs every six hours and can be started manually. Add the PostgreSQL URL as a repository secret named `DATABASE_URL`. GitHub's scheduler can delay runs; the job is a collection mechanism, not an exact-time service-level guarantee.

## First deployment checklist

1. Create Supabase PostgreSQL and retain its credentials privately.
2. Deploy the Render Blueprint and set the secrets and allowed origin.
3. Confirm `/api/v1/health` reports database connectivity.
4. Configure repository secret `DATABASE_URL` and variable `API_BASE_URL`.
5. Enable GitHub Pages with Actions, then run the deploy workflow.
6. Add the Pages origin to Render's `CORS_ORIGINS` and redeploy if needed.
7. Create a location and confirm the dashboard can reach the API.

