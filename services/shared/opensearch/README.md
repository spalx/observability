# opensearch

A single OpenSearch node (pinned) with OpenSearch Dashboards, for logs sent over OTLP through an
OpenTelemetry Collector.

- **Indices:** logs go into daily `otel-logs-<yyyy.MM.dd>` indices, for example from the Collector's
  `opensearch` exporter at `http://opensearch:9200`.
- **Retention:** the `housekeeping` container applies a lifecycle policy that deletes each index
  14 days after it was created. Every hour, it also deletes the oldest indices while all of them
  together exceed `LOG_INDEX_MAX_BYTES` (15 GiB by default), never the newest.
  When a group's age changes, its policy is updated at the next start, and the indices that already
  carry it move to the new age; a restart with the same ages changes nothing.
- **Dashboards** listens on the host's loopback only, at `127.0.0.1:5601`. Reach it through an SSH
  tunnel. The `otel-logs-*` index pattern is created for you.
- **Security plugin off.** OpenSearch publishes no port, so only containers on its networks can reach
  it. Store only data that has already been masked.
- **Health:** OpenSearch is healthy while its cluster status is green or yellow, Dashboards while its
  status API answers, and housekeeping while its latest pass, at most an hour old, ran every size check.
- **Setup never holds up the size checks:** housekeeping sets up the lifecycle policies, the index template and the
  index pattern at its first pass. Past the flood-stage watermark, the index pattern and any new policy are refused,
  because the indices that store them are read-only. Housekeeping logs that, still runs the size checks, which only
  delete indices, and retries setup every minute until it succeeds. After that, it runs hourly.
- **One node, no replicas:** each hourly pass sets every index, the default for new indices and ISM's history
  indices to 0 replicas, so a yellow cluster means something is really wrong. Past the flood-stage watermark,
  indices refuse the change. It is logged and retried, and never holds up the size checks.
- **Metrics:** `opensearch-exporter` (the community Elasticsearch exporter, pinned) serves cluster status, disk
  against the watermarks, and JVM heap on port 9114 of `opensearch-network`, for Prometheus. It answers, and stays
  healthy, while OpenSearch is down.
- **Housekeeping heartbeat:** with `OTEL_EXPORTER_OTLP_METRICS_ENDPOINT` set to an OTLP/HTTP metrics URL, for
  example a Collector's `http://otel-collector:4318/v1/metrics`, each successful pass posts the gauge
  `opensearch_housekeeping_last_success_timestamp_seconds` there, under `service.name` `opensearch-housekeeping`.
  Unset, nothing is sent.
- **Data directory:** with `OPENSEARCH_DATA_DIR` in `.env` (see `.env.example`) empty, the indices live in the
  `opensearch-data` volume. Set it to a host directory, for example one on a volume of its own, to keep them there.
  The directory must exist and be owned by user 1000, which OpenSearch runs as.
- **Memory:** OpenSearch 3 GB with a 1 GB heap, Dashboards 1 GB, housekeeping and the exporter 64 MB each. On Linux the host needs
  `vm.max_map_count` of at least 262144.

Join the `opensearch` container to the network your Collector is on, and `opensearch-exporter` to your
Prometheus's, then start it:

```bash
docker compose up -d
```
