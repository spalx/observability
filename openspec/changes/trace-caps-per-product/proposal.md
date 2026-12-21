## Why

Every product's traces are capped at the same 10 GiB. A product that sends a lot of spans fills its cap in a day or
two, so its traces cover far less than the 7 days the others keep, and the evidence for an incident is gone before
anyone looks for it. The data volume has room for more, but nothing lets one product have a bigger cap.

OpenSearch also runs with a 1 GB heap. Reading a large day of traces at once trips its memory limit, and while it is
tripped it refuses every product's writes.

## What Changes

- `TRACE_CAPS_GIB` in `env/.env` sets a product's trace cap in GiB, as `<product>=<GiB>` pairs, for example
  `TRACE_CAPS_GIB="alpha=40"`. A product it doesn't name keeps 10 GiB. `scripts/generate.sh` refuses a pair whose
  product isn't in `PRODUCTS` or whose size isn't a whole number from 1 to 1000.
- On this server OpenSearch gets a 2 GB heap in a 4 GB container, instead of the shared service's 1 GB in 3 GB.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `telemetry-storage`: a product's trace cap can be set per product; 10 GiB stays the default.

## Impact

`scripts/generate.sh`, `env/.env.example`, `infra/docker/opensearch/compose.yml` and the README. Deploying it
regenerates the housekeeping retention groups and recreates OpenSearch, which pauses intake while it restarts.
