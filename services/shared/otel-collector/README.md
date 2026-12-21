# otel-collector

An OpenTelemetry Collector (contrib distribution, pinned) that receives traces and metrics over OTLP/HTTP.

- **Receives:** OTLP over HTTP on port `4318`. Point services at it with
  `OTEL_EXPORTER_OTLP_ENDPOINT=http://otel-collector:4318`.
- **Metrics** go to Prometheus's OTLP receiver at `http://prometheus:9090/api/v1/otlp`. While
  Prometheus is unreachable, they are retried for a minute and then dropped.
- **Traces** are only counted in the log, at `basic` verbosity, so no span attribute is written there.
- **Health:** the `health_check` extension answers on `127.0.0.1:13133`, inside the container only.
  The image is distroless, so the `Dockerfile` copies a static busybox in for the healthcheck.
- **Memory:** limited to 1 GB, with `GOMEMLIMIT` at 80% of it. `memory_limiter` refuses data above 60% of the limit.
  A batch holds at most 8,192 items, and each exporter queues at most 32 MiB, so a slow store refuses only its own
  data.
- **Forwarded logs:** a `fluent_forward` receiver on port `24224` takes logs that a container's Docker `fluentd`
  logging driver sends, named after the driver's tag. Their pipeline drops stdout lines that aren't JSON from a
  container labelled `logs.access-log=true` (passed with the driver's `labels` option), makes a JSON line's fields
  attributes, cuts every query string, masks an nginx error line's `client:` address and the values Postgres quotes
  (`STATEMENT`, `parameters`, `Key (…)=(…)`, `Failing row contains`), then masks like every log. Records with a
  `status` also become `http.server.edge.requests` and `http.server.edge.duration` metrics. A `spalx/db-backup`
  sidecar's `[…] Backup job completed` line becomes the gauge `db.backup.last_success.timestamp`, the line's time in
  Unix seconds, under the sidecar's tag. The stack decides where
  the port is reachable.
- **Log counts:** a `logs/severity` pipeline counts the OTLP log records as `log.records`, by service name and a
  `log.severity` taken from the severity number (`TRACE`, `DEBUG`, `INFO`, `WARN`, `ERROR`, `FATAL` or
  `UNSPECIFIED`). Prometheus stores them as `log_records_total`. Only the count leaves that pipeline, and the stored
  records are unchanged.
- **Masking:** before logs and traces are stored, `transform/mask`, `transform/mask-spans` and `redaction` mask
  personal fields and secrets by key name, and emails, card numbers (`[CARD]`) and passport-like path segments
  (`/AB1234567`) by pattern. Card numbers are matched by issuer prefix and card length,
  with no Luhn check. On a span with `http.route`, a path segment whose route parameter is named after a masked key
  (`/users/:phoneNumber`, `/lookup/:passport`) becomes `[REDACTED]` in `url.path`, `http.target`, `url.full` and
  `http.url`.
- **A stack's own masking:** the keys and patterns above are generic. A stack adds its own keys in
  `OTEL_MASK_EXTRA_KEYS`, which every key list ends with: alternatives each starting with `|`, without backslashes,
  such as `|order_?secret|vin`. They match JSON keys as written and route parameters in any case, so `_?` covers
  snake_case and camelCase. Its own value patterns, such as its country's phone numbers, go in a config file mounted
  at `/etc/otelcol-contrib/stack.yaml`, which the Collector merges over `config.yaml`: it fills the empty
  `transform/mask-stack` (log and span event statements) and `redaction/stack` (`blocked_values`), which run after the
  generic rules. Without either, only the generic rules apply.
- **Its own metrics** (received, refused, sent, failed and queued, per signal and exporter) are served in
  Prometheus format on port `8888` of its networks, for Prometheus to scrape. Failure counters appear
  after the first failure.

It publishes no port. Join it to the network your services and Prometheus share, then start it:

```bash
docker compose up -d
```
