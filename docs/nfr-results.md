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
