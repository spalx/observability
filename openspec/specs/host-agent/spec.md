# host-agent Specification

## Purpose
An agent on each product host collects its host's metrics, its containers' logs and its services' telemetry, and pushes them to the server, queueing on disk while the server is unreachable.

## Requirements

### Requirement: An agent on each product host collects its host's telemetry
A product host SHALL run the agent from `agent/`: an OpenTelemetry Collector, node-exporter and cAdvisor. The agent
SHALL:
- scrape node-exporter and cAdvisor every 15 seconds and label the series `instance=<HOST_NAME>`;
- receive the host's container logs from Docker's `fluentd` driver on the host's loopback, port 24224;
- receive the product's services' OTLP traces, metrics and logs on port 4318, on the product's Docker network, under
  the name `otel-collector`.

Nothing in the agent SHALL listen on a public port. The agent SHALL be product-neutral: the product's name, host name,
network, endpoint and token come from its env file.

#### Scenario: alpha's host reports
- **WHEN** the agent runs on a product's host with `HOST_NAME=alpha-prod`
- **THEN** the server has `node_filesystem_avail_bytes{product="alpha", instance="alpha-prod"}` and alpha's container
  memory series

#### Scenario: An alpha service sends a trace
- **WHEN** an alpha service with `OTEL_EXPORTER_OTLP_ENDPOINT=http://otel-collector:4318` handles a request
- **THEN** its span reaches alpha's Jaeger on the server

### Requirement: The agent keeps data while the server is unreachable
While the endpoint is unreachable, the agent SHALL keep what it holds in a queue on the host's disk, capped at 1 GB.
It SHALL send that data in order once the endpoint answers again. It SHALL keep retrying for up to 2 hours, and then
drop the oldest data. The agent's memory SHALL stay under its limit throughout. A container SHALL log to the agent
asynchronously, so a stopped agent never blocks it.

#### Scenario: The server is down for half an hour
- **WHEN** the endpoint doesn't answer for 30 minutes and then comes back
- **THEN** the logs written in those 30 minutes reach OpenSearch

#### Scenario: The agent is stopped
- **WHEN** the agent is stopped and an alpha container is restarted
- **THEN** the container starts and serves as usual
