# perses

Perses (pinned) with dashboards over Prometheus, defined as files.

- **Datasource:** the `prometheus` global datasource, at `http://prometheus:9090`.
- **Dashboards:** an `Observability` project with Services (request rate, 5xx ratio, latency
  percentiles per service, per route for services whose framework reports `http.route`, failed internal calls by
  action from `transport_calls_total`, and log lines by level from a Collector's `log_records_total`), Node
  runtime (event loop, heap, GC), Host (node-exporter) and Containers (cAdvisor), Telemetry pipeline
  (what the Collector and Jaeger received, refused, sent and dropped, queue fill, and Prometheus's own
  health; and OpenSearch's status, disk against its watermarks, heap and housekeeping, from an Elasticsearch
  exporter scraped as job `opensearch` and the `opensearch_housekeeping_last_success_timestamp_seconds` gauge), and
  Queues (BullMQ jobs per state, outcome and duration, and
  each Redis's memory and evictions, as `@spalx/telemetry-pkg` reports them), and Kafka (consumer lag, messages
  consumed and produced, and brokers, from a Kafka exporter scraped as job `kafka`), and Postgres (connections,
  transactions, locks, size and the slowest normalized queries, from Postgres exporters scraped as job `postgres`
  with a `service` label), and Reverse proxy (edge requests, statuses and latency per host, from the Collector's
  `http.server.edge.*` metrics, job `reverse-proxy`). They expect OpenTelemetry
  metrics with `job` set to the service name, and the Collector, Jaeger and Prometheus scraped as jobs `otel-collector`, `jaeger` and
  `prometheus`.
- **A stack's own dashboards,** such as one over its business metrics, go in a directory mounted at
  `/etc/perses/provisioning.d`, which Perses provisions besides `provisioning/`, for example as
  `dashboards/<name>.yaml` in the `Observability` project. Without the mount, only the dashboards here load.
- **Defined in `provisioning/`:** the files are built into the image and loaded on start. A UI edit
  lasts until the container is recreated. To keep a change, download the dashboard's YAML from the UI
  and commit it.
- **UI** on the host's loopback only, at `127.0.0.1:8080`. Reach it through an SSH tunnel.
- **Auth off:** anyone who can reach Perses can use its datasource proxy. Keep it off public networks.
- **Health:** `/api/v1/health`, checked from inside the container with a copied static busybox.
- **Memory:** limited to 256 MB.

Join it to the network Prometheus is on, then build and start it:

```bash
docker compose up -d --build
```
