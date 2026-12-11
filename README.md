# jaeger

Jaeger 2 (pinned), storing traces in OpenSearch.

- **Receives** OTLP over HTTP on port `4318`, for example from an OpenTelemetry Collector.
- **Stores** spans in OpenSearch at `http://opensearch:9200`, in daily `jaeger-span-<yyyy-mm-dd>` and
  `jaeger-service-<yyyy-mm-dd>` indices, with 1 shard and 0 replicas. Retention is up to OpenSearch,
  for example its index lifecycle policies.
- **UI** on the host's loopback only, at `127.0.0.1:16686`. Reach it through an SSH tunnel. The API
  is under `/api/v3/`.
- **Health:** the `healthcheckv2` extension answers on `127.0.0.1:13133`, inside the container only.
- **Memory:** limited to 512 MB.
- **Its own metrics** are served in Prometheus format on port `8888` of its networks, for Prometheus to
  scrape. Spans that never reached OpenSearch are counted by `jaeger_storage_bulk_index_errors`, since the
  exporter reports spans sent before the store writes them.

Join it to the network your Collector and OpenSearch share, then start it:

```bash
docker compose up -d
```
