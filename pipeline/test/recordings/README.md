# Upstream recordings

Raw responses captured once from the live APIs on 2026-12-06. Tests read these files and never
touch the network.

| File | Request |
|------|---------|
| `open-meteo-muenchen.json` | `GET https://api.open-meteo.com/v1/forecast?latitude=48.1374&longitude=11.5755&current=temperature_2m,weather_code,cloud_cover,precipitation,snowfall,wind_gusts_10m,is_day&hourly=temperature_2m,weather_code,cloud_cover,precipitation,snowfall&timezone=GMT&forecast_days=3&wind_speed_unit=kmh` |
| `met-norway-muenchen.json` | `GET https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=48.1374&lon=11.5755` with `User-Agent: Meanwhile/0.1 (+https://example.invalid/contact)` |
| `nager-de-2026.json` | `GET https://date.nager.at/api/v3/PublicHolidays/2026/DE` |
| `nager-de-2027.json` | `GET https://date.nager.at/api/v3/PublicHolidays/2027/DE` |

Munich (GeoNames 2867714) is the recording city. Nager.Date returns all subdivisions of a country
in one response, so the same files serve Hamburg (2911298) in the days tests.

Do not edit these files by hand. To refresh, call each URL once and replace the file.
