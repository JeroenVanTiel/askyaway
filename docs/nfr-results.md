# NFR results

Measured results for the non-functional requirements in spec section 10. Rows stay empty until
measured; do not fill them with estimates.

## NFR-002 Place file latency

Target: p95 under 300 ms from European clients for cached files; under 3 s for synchronous builds.

| Date | Environment | Case | Client location | Method | Samples | p50 | p95 | Result |
|------|-------------|------|-----------------|--------|---------|-----|-----|--------|
|      |             | cached |               |        |         |     |     |        |
|      |             | synchronous build |      |        |         |     |     |        |

Status: **not measured** (T035, S05). Needs a Cloudflare account, a staging deploy and an EU
latency measurement.

## NFR-003 Cost and NFR-004 Upstream calls

Targets: under 60 EUR/month at 1,000 MAU and under 250 EUR/month at 100,000 MAU (NFR-003); at most
one weather API call per active city per refresh (NFR-004).

| Date | Environment | Cities | Run duration | Upstream calls (open_meteo / nager / other) | Projected monthly cost | Result |
|------|-------------|--------|--------------|----------------------------------------------|------------------------|--------|
|      |             |        |              |                                              |                        |        |

Status: **not measured** (T044, S06). Needs a Cloudflare account and a staging deploy. The tool is
ready: `npx tsx tools/m0-run.ts --base-url https://<staging-host>` (`--mock` only tests the tool).
