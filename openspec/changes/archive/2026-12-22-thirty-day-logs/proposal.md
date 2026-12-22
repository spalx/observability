## Why

Logs are kept 14 days. Tracing how someone got into a host needs its proxy and SSH records for longer than it takes to
notice, and 30 days is what metrics already keep.

## What Changes

- Every product's logs are kept 30 days instead of 14, and this server's own 30 instead of 7. Traces stay at 7.
- A log cap per product, `LOG_CAPS_GIB` in `env/.env`, like the trace caps: 10 GiB unless named. The one 15 GiB cap for
  all was too small for a busy product's 30 days and more than a quiet one needs. This server's own is 10 GiB.
- The shared OpenSearch service is updated: a changed age now reaches the logs already stored.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `telemetry-storage`: logs are kept 30 days, with a cap per product.

## Impact

- `scripts/generate.sh` and its first test, `env/.env.example`, `services/shared/opensearch`, README.
- A server must set `LOG_CAPS_GIB` before it regenerates, for any product with over 10 GiB of logs: without it, that
  product's oldest logs are deleted down to 10 GiB at the first size check.
