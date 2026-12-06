# pipeline

Cloudflare Worker that builds and serves place files (spec sections 4, 5, 7.1, 7.2). Contract:
`schemas/pipeline-v1.yaml` and `schemas/place-file.v1.schema.json` (locked).

## Endpoints

| Route | Behaviour |
|-------|-----------|
| `GET /v1/places/{city_id}.json` | R2 object younger than 3 h: return it. Older: return it and enqueue a rebuild. Absent: build synchronously (8 s budget) and return; 503 `build_failed` + `Retry-After` if that fails. 400 `invalid_city_id` for non-numeric ids, 404 `unknown_city` for ids not in the city index. Records `last_requested_at` (date only) in KV. |
| `GET /v1/health` | `{ version, active_cities_7d, place_files }`, `Cache-Control: no-store`. `upstream_calls_today` (optional in the contract) is not implemented. |

No other method is routed; POST, PUT, PATCH and DELETE answer 405 without reading the body.

## Layout

| Path | Role |
|------|------|
| `src/routes.ts` | Router and rebuild-queue consumer |
| `src/build.ts` | Assembles, validates and stores a place file |
| `src/weather/` | Open-Meteo and MET Norway adapters, one normalised shape |
| `src/days.ts`, `src/admin1-iso.ts` | Nager.Date holidays plus important days |
| `src/summary-key.ts` | WMO code to `wx.*` key |
| `src/registry.ts` | KV registry (`req:<city_id>` = last requested date) |
| `src/city-ids.ts` | City id set and metadata, derived from `data/city-index.v1.json.gz` |
| `src/generated/validate-place-file.js` | Standalone Ajv validator, committed (see below) |
| `scripts/` | `gen-city-lookup.ts`, `gen-validators.ts` |
| `test/recordings/` | Captured upstream responses (see its README) |

## Bindings and secrets

`wrangler.toml` declares R2 `PLACES` (key `places/<id>.json`), KV `REGISTRY` (keys `req:<id>`,
`hol:<CC>:<year>`) and queue `REBUILD_QUEUE`. The KV id in the file is a placeholder.

Secrets are referenced by name only and set with `wrangler secret put`: `OPEN_METEO_KEY` (optional;
the free endpoint is used when absent) and `FCM_SERVICE_ACCOUNT` (S06). CI runs gitleaks.

**Before production the owner must set a real contact in `MET_USER_AGENT`** (`wrangler.toml`
`[vars]` or an environment override). The default `Meanwhile/0.1 (+https://example.invalid/contact)`
is a placeholder, and MET Norway may block clients without a working contact. Open-Meteo's free
endpoint is non-commercial only (OQ-03): set `OPEN_METEO_KEY` for a commercial plan.

## Tests

`npm test` from the repo root (or `npm test -w pipeline`). Tests run in Node; R2 and KV are real
Miniflare instances (`test/helpers/bindings.ts`), the queue is a recorder, and `fetch` is stubbed
so nothing touches the network. `@cloudflare/vitest-pool-workers` is not used because it requires
vitest 4 and the repo is on vitest 5.

`npm run bundle:dry-run -w pipeline` regenerates the city lookup and bundles with wrangler
(`--dry-run`, no login, no deploy).

## Upstream fields to place file

| Place file | Open-Meteo (`current` / `hourly`) | MET Norway compact |
|------------|-----------------------------------|--------------------|
| `now.temp_c`, `hourly[].temp_c` | `temperature_2m` | `instant.air_temperature` |
| `wmo_code` | `weather_code` | `next_1_hours.summary.symbol_code`, mapped (sleet has no code in Open-Meteo's set: 66/67) |
| `cloud_cover` | `cloud_cover` | `instant.cloud_area_fraction`, rounded |
| `precip_mm` | `precipitation` | `next_1_hours.details.precipitation_amount` |
| `snowfall_cm` | `snowfall` | precipitation of snow symbols x 1 (10:1 assumption); 0 otherwise |
| `now.wind_gust_kmh` | `wind_gusts_10m` | absent (compact has no gust) |
| `now.is_day` | `is_day` | sky-model sun altitude above the horizon |
| `now.summary_key` | derived from `wmo_code` and `is_day` | same |
| `hourly[].t` | `time` (GMT) | `time` |

Both start at the current UTC hour and give exactly 48 hours. MET's hourly precipitation and
symbol describe the hour that starts at `t`, Open-Meteo's precipitation the hour that ends at `t`.

## Days

Holidays come from Nager.Date (`/api/v3/PublicHolidays/{year}/{CC}`), cached per country and year
in KV for 30 days. Only entries with type `Public` count. A holiday with `counties` is included
only when the city's admin1 maps to one of those ISO 3166-2 codes.

The city index carries the English GeoNames admin1 *name* (GeoNames numeric codes are not ISO), so
`src/admin1-iso.ts` maps name to ISO 3166-2 for DE, AT, CH, ES, GB, CA, AU and US. A test checks
the table against every admin1 name in the index. Gaps:

- Countries not in the table get national holidays only; regional ones are dropped, never guessed.
- Resolution is admin1: municipal holidays cannot be separated from the rest of the state.
- GB cities with no admin1 in the index get no regional holidays.
- `name_key` is `day.<slug of the English name>`; one alias maps "Second Day of Christmas" to the
  existing catalogue key. Holidays without a catalogue key rely on `name_local` and `name_en`.
- A Nager.Date outage drops public holidays from that build (important days stay) and is not cached.

Window: 60 local days starting today in the city's time zone, sorted by date, public holidays
before important days on the same date.

## Generated files

- `src/generated/city-lookup.bin` (git-ignored) is rebuilt by wrangler's `[build]` command. It is
  the id set plus name, country, admin1, coordinates and time zone for all 172,278 cities, about
  4.4 MB raw. The dry-run bundle is 4.5 MB raw, 2.1 MB gzip (limit 3 MB).
- `src/generated/validate-place-file.js` is the place-file schema compiled to standalone code,
  because Workers forbid Ajv's runtime code generation. A test fails if it is out of date;
  regenerate with `npx tsx pipeline/scripts/gen-validators.ts`.

## Notes for later sprints

- `buildAndStore(deps, city, nowMs, moments?)` writes the place file. When `moments` is omitted it
  keeps the previous file's moments, so S06 owns computing, pruning and passing them.
- Rebuild queue messages are `{ "city_id": "<id>" }`; the consumer skips cities rebuilt in the
  meantime. Cron triggers are not declared yet (S06).
- KV `req:<id>` carries the date as value and as metadata `{ d }`; the prune job can list on it.
- R2 objects carry `customMetadata.generated_at` for freshness checks.
