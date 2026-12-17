## Why

Products depend on outside services: payment gateways, carriers, mail and CRM providers. When one fails, what arrives
is a general error alert from the product's own service, and someone has to work out that the cause is outside. When
one only becomes slow, usually nothing arrives.

Every product's services already measure their outgoing HTTP calls, as `http_client_request_duration_seconds`. Nothing
reads it.

## What Changes

- Two alerts, in this server's own rules, for any outside host any product calls, with no list to keep:
  - `OutsideServiceFailing`: calls to it get no answer, server errors or rate limits, or have their credentials
    refused, far above the near-zero share that is usual.
  - `OutsideServiceSlow`: its answers take over three times as long as usual.
- Each names the service, the product, and the kind of failure or the usual time. Normal answers such as a 404 or a
  declined request never count.
- A server can give hosts readable names, and name its own hosts so they are left out, in one untracked rule file. An
  example is tracked.
- An Outside services dashboard: each service's success rate, speed and calls, and its failures by kind.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `alerting`: an outside service that fails or slows down alerts, naming it and the product.
- `dashboards`: the server shows an Outside services dashboard of its own.

## Impact

`infra/docker/prometheus/` (rules and tests), `infra/docker/perses/` (the dashboard and its mount), `env/prometheus/`
(the example names file) and the README. Nothing changes on product hosts or in the shared services.
