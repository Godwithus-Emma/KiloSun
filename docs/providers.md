# Weather providers

## Open-Meteo

Open-Meteo is the required starting weather source. The backend uses its Forecast API for current model estimates, hourly values, and daily forecasts, and its Geocoding API for submitted place searches. The app labels current values as modelled estimates and does not call them station observations.

The in-process forecast cache is 10 minutes. Geocoding results are cached in process for six hours. This reduces duplicate calls but does not provide a shared cache across Render restarts or multiple workers.

The non-commercial API is limited by the provider's current published usage terms and requires CC BY 4.0 attribution. The dashboard names Open-Meteo and displays the license URL. Re-check the provider terms before public or commercial use. No paid endpoint or fallback is configured.

## Location search and maps

Open-Meteo Geocoding results are based on GeoNames and include location timezone where available. The location editor names GeoNames as the place-search source. Coordinate-only entries request Open-Meteo's coordinate-derived timezone; the forecast result is cached for the weather dashboard.

The map currently uses `tile.openstreetmap.org` with visible OpenStreetMap contributor attribution. The public tile service has a usage policy and is not an unlimited tile host. Review that policy before increasing usage.

## Aviation Weather Center METAR/SPECI

The station adapter uses the documented `GET /api/data/metar` endpoint with `format=json`, a geographic `bbox`, and a six-hour observation window. It sets a custom user agent, uses HTTPS, caches responses for five minutes, and keeps each request below the provider's published rate limit. The bounding box is around the selected coordinates; returned stations are filtered to 260 km and ranked with distance, report age, data completeness, and elevation difference.

Only records whose `metarType` is `METAR` or `SPECI` are included. The UI calls these airport observations and shows the ICAO identifier, station coordinates, observation age, raw report, and ranking reasons. DNMM appears when its report is returned by the same global search. These values do not claim to measure conditions at the saved location.

The stations screen compares the selected Open-Meteo current model estimate with the best-ranked METAR/SPECI for temperature and wind. Wind is converted from knots to km/h. The UI also displays report age and station distance and warns that a model estimate and airport report can refer to different places and times. This is contextual comparison, not forecast-accuracy scoring.

## Optional providers

NiMet documents `https://api.nimet.gov.ng/api` and says protected requests require an `x-api-key` ([NiMet Weather API](https://nimet.gov.ng/weatherapi)). The settings include a server-only `NIMET_API_KEY` placeholder, but no NiMet adapter is enabled because data access, endpoints, and personal-use terms need confirmation against an issued key and its current account terms. Never put this key in Flutter.

Google Weather remains disabled: Google's current usage documentation says each project must enable billing and authenticate requests ([Google Weather usage and billing](https://developers.google.com/maps/documentation/weather/usage-and-billing)). IBM and Met Office adapters are not implemented; no unsupported provider values are added to comparisons. Google Weather is not part of the free-only deployment path.


