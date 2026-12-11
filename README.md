# observability

The central observability server. Every product's hosts push their logs, traces and metrics here, and this server
alerts on them. Each product is told apart by the `product` label, which comes from the token it pushes with.

| Piece | Where | What it does |
|---|---|---|
| reverse-proxy | `services/core/reverse-proxy/` | nginx on 443, with a Let's Encrypt certificate that a certbot service beside it renews. Port 80 answers only Let's Encrypt's challenge. It accepts `POST /v1/{traces,metrics,logs}` only with a product's token, and passes the push to the Collector with the product's name. `/healthz` is for the uptime monitor |
| otel-collector | `services/shared/`, plus `infra/docker/otel-collector/central.yaml` | It labels each push with its product and masks personal data in logs and spans. It routes each product's logs to its own index and its traces to its own Jaeger, and sends all metrics to Prometheus |
| opensearch | `services/shared/` | Logs in `otel-logs-<product>-*` and traces in `<product>-jaeger-*`, with retention groups per product set in `infra/docker/opensearch/compose.yml` |
| jaeger-&lt;product&gt; | `infra/docker/jaeger/` | One Jaeger per product, with its own index prefix and UI port |
| prometheus | `services/shared/`, plus `infra/docker/prometheus/` | Every product's metrics, labelled `product`. Kept 30 days or 30 GB, shared by all products. It also runs Alertmanager, node-exporter and cAdvisor for this server |
| perses | `services/shared/` | Dashboards, with a Product picker |
| agent | `agent/` | Runs on each product host. Not started here |

Shared services are vendored from `spalx/*` and changed only in qmobile-mono, which publishes them. Run
`scripts/update-subtrees.sh` to pull them in.

## Running the server

```sh
scripts/run-all.sh prod          # everything, in order
scripts/run-service.sh <service> # one service
```

Before anything starts, a run checks the following, and changes nothing if one fails:
- Every service with a `.env.example` has `env/<service>/.env`.
- The data directories are set correctly in prod.
- `env/reverse-proxy/tokens.conf` exists. In prod, it holds no example token, and no two products share a token.
- In prod, the endpoint's certificate has been issued. Dev puts a self-signed one in its place.

Untracked, per machine:

| File | Holds |
|---|---|
| `env/prometheus/.env` | SMTP, the alert email address, Telegram, the uptime monitor's heartbeat URL and token, and `PROMETHEUS_DATA_DIR` and `ALERTMANAGER_DATA_DIR` |
| `env/opensearch/.env` | `OPENSEARCH_DATA_DIR` |
| `env/reverse-proxy/tokens.conf` | One `"Bearer <token>" <product>;` line per product, from `tokens.conf.example` |

On the server, the data directories are on the volume:
- `opensearch/`, owned by uid 1000;
- `prometheus/` and `alertmanager/`, owned by uid 65534.

## The endpoint's certificate

The host name is `telemetry.syc.co.il`, an A record at Wix (the zone's DNS host) pointing at the server. The proxy
serves a Let's Encrypt certificate:

1. **Issue it once,** before the proxy first starts. Ports 80 and 443 must be open in ufw. The script answers the
   challenge on port 80 itself, registers without an email address, and accepts Let's Encrypt's terms:

   ```sh
   scripts/issue-certificate.sh telemetry.syc.co.il
   ```

2. **Renewal is automatic.** The `certbot` service renews it through the proxy's port 80 once it is within 30 days
   of expiry, trying twice a day. nginx reloads every 12 hours, so the new certificate is in use within that time.
   The uptime monitor alerts if the certificate nears expiry anyway.

Both live in the Docker volume `observability-letsencrypt`.

## Opening the UIs

They listen on the server's loopback only. Open them with one tunnel:

```sh
ssh -N -L 18080:127.0.0.1:8080 -L 15601:127.0.0.1:5601 -L 26686:127.0.0.1:16686 root@<server>
```

| UI | Local port | Server port |
|---|---|---|
| Perses | 18080 | 8080 |
| OpenSearch Dashboards | 15601 | 5601 |
| Jaeger, Hoam | 26686 | 16686 |

In OpenSearch Dashboards, filter logs by `resource.product`. A log's attributes are one `flat_object` field, so a product can log one attribute with different types without losing lines. Search them by their dotted path, such as `attributes.candidate`. They can't be aggregated or compared as numbers; metrics belong in Prometheus. In Perses, pick the product first.

## Running the agent on a product host

1. Clone this repo to `/home/observability`.
2. Copy `agent/.env.example` to `agent/.env` and fill in:
   - the endpoint;
   - the product's token (the same as in the server's `tokens.conf`);
   - `HOST_NAME`, which names the host in alerts and dashboards;
   - `AGENT_NETWORK`, the product's Docker network.
3. Run `docker compose up -d --build --wait` in `agent/`.

On the product's network, the agent is `otel-collector`. The product's services send OTLP to
`http://otel-collector:4318`, and its other containers log through Docker's `fluentd` driver to
`127.0.0.1:24224` with `fluentd-async`. While the server is unreachable, the agent queues data on disk, up to 1 GB
and for up to 2 hours, then sends it in order.

## Adding a product

1. **Token:** `openssl rand -hex 32`. Add a line for it in `env/reverse-proxy/tokens.conf` and in the example, then
   restart the proxy.
2. **Collector:** in `infra/docker/otel-collector/central.yaml`, add:
   - a route in `routing/logs` and in `routing/traces`;
   - the `opensearch/<product>` and `otlphttp/jaeger-<product>` exporters;
   - the `logs/<product>` and `traces/<product>` pipelines.
3. **Jaeger:** add a `jaeger-<product>` service in `infra/docker/jaeger/compose.yml`, with its own `<product>.yaml`
   (`index_prefix`) and its own loopback UI port. Add its scrape target to `infra/docker/prometheus/prometheus.yml`.
4. **Retention:** add the product's two retention groups in `infra/docker/opensearch/compose.yml`.
5. **Docs:** add the UI port to the table above.
6. **Agent:** run it on the product's hosts.
