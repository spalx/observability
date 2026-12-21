## Why

Nothing limits how fast one product can push. A product's agent stuck retrying in a loop could take the endpoint's
and the Collector's capacity from every other product. A burst of data is already contained by the Collector's
bounded queues, but a flood of requests is not.

## What Changes

- The endpoint lets each product push at most 20 requests a second, with bursts up to 200, about three times the
  busiest product's peak. Past that it answers `429`, which agents retry later. Other products are unaffected.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `telemetry-intake`: each product's pushes are rate-limited at the endpoint.

## Impact

`services/core/reverse-proxy/nginx.conf`. Deploying it reloads the proxy.
