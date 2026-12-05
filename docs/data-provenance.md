# Data provenance

| Displayed data | Classification | Source label |
|---|---|---|
| Current conditions from the Open-Meteo Forecast API | Modelled current weather | Current estimate · Open-Meteo |
| Upcoming hourly values | Forecast | Hourly forecast · Open-Meteo |
| Daily outlook | Forecast | Daily forecast · Open-Meteo |
| METAR/SPECI | Airport observation | Airport observation · Aviation Weather Center · station ID |
| Historical archive | Reanalysis | Historical reanalysis estimate · Open-Meteo |

The weather API response includes provider, product, classification, retrieval time, and timezone. Open-Meteo current conditions are model-based; they do not represent a direct measurement at the saved location. Historical reanalysis is also a model reconstruction. METAR/SPECI data is directly reported by an airport station, with its own station ID, coordinates, elevation, report age, and raw report string. It is not presented as a direct measurement at the saved location.

The stations screen can place the Open-Meteo current model estimate beside the nearest suitable AWC airport observation. A shown temperature difference is a raw contemporaneous difference only; the values can refer to different observation times, station elevation, and geography. It is not a forecast error or accuracy metric.

