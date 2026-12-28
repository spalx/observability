# observability

A central observability server for several products. Each product's hosts push their logs, traces and metrics to it,
and it stores them per product, alerts on them, and shows them on dashboards. A product is told apart by the `product`
label, which comes from the token it pushes with, never from what it sends.

It assembles [`spalx/otel-collector`](https://github.com/spalx/otel-collector),
[`spalx/opensearch`](https://github.com/spalx/opensearch), [`spalx/jaeger`](https://github.com/spalx/jaeger),
[`spalx/prometheus`](https://github.com/spalx/prometheus) and [`spalx/perses`](https://github.com/spalx/perses), vendored
as git subtrees, with what a server for several products needs on top.

| Piece | Where | What it does |
|---|---|---|
| reverse-proxy | `services/core/reverse-proxy/` | nginx on 443, with a Let's Encrypt certificate that a certbot service beside it renews; port 80 answers only Let's Encrypt's challenge. It accepts `POST /v1/{traces,metrics,logs}` only with a product's token, and passes the push on with the product's name. `/healthz` is for an uptime check |
| otel-collector | `services/shared/`, plus `infra/docker/otel-collector/` | Labels each push with its product, masks personal data in logs and spans, routes each product's logs to its own indices and its traces to its own Jaeger, and sends all metrics to Prometheus |
| opensearch | `services/shared/`, plus `infra/docker/opensearch/` | Logs in `otel-logs-<product>-*` and traces in `<product>-jaeger-*`, with retention groups per product. A log's attributes are one `flat_object` field, so no line is refused for giving an attribute another type. Here OpenSearch has a 2 GB heap in 4 GB, twice the shared service's |
| jaeger-&lt;product&gt; | generated | One Jaeger per product, with its own index prefix and UI port |
| prometheus | `services/shared/`, plus `infra/docker/prometheus/` | Every product's metrics, labelled `product`, kept 30 days or 30 GB, shared by all products. Alertmanager, node-exporter and cAdvisor for this server too |
| perses | `services/shared/`, plus `infra/docker/perses/` | Dashboards, with a Product picker |
| backup-monitor | `services/core/backup-monitor/` | Lists the products' backup buckets and alerts on a backup that is late or far smaller than the one before it |
| agent | `agent/` | Runs on each product host; not started here |

## Products

The products this server receives are one list, `PRODUCTS` in `env/.env` (see `env/.env.example`).
`scripts/generate.sh` writes each product's configuration into `generated/` from it:

- the Collector's routes, exporters and pipelines for the product;
- the product's Jaeger, with its own index prefix and UI port on the host's loopback: 16686 for the first product in
  the list, 16687 for the second, and so on;
- the product's retention groups: logs 30 days or 10 GiB and traces 7 days or 10 GiB, or the caps `LOG_CAPS_GIB` and
  `TRACE_CAPS_GIB` give it. Whichever comes first deletes the product's oldest day. A changed age or cap takes effect
  when `scripts/run-service.sh opensearch prod` runs, for what is already stored too;
- the Jaeger's scrape target.

The run scripts generate it first; `generated/` is never edited by hand.

**Adding a product:**

1. Add its name to the end of `PRODUCTS`. A name is lowercase letters, digits and hyphens, and adding at the end keeps
   the other products' UI ports.
2. Add its token to `env/reverse-proxy/tokens.conf`, one line per product. Generate it with `openssl rand -hex 32`.
3. Run `scripts/run-all.sh prod`.
4. Run the agent on the product's hosts with the same token.

A run refuses to start while a product has no token, a token names a product not in the list, two products share a
token, or (in production) a token is still the example's.

## Masking

The Collector masks personal data and secrets in logs and spans with the shared rules: generic keys, emails, card
numbers and passport-like path segments. A server whose products' data needs more adds it, per machine and untracked:

- `OTEL_MASK_EXTRA_KEYS` in `env/.env`: field names, as alternatives each starting with `|` and without backslashes,
  such as `|order_?secret|vin`. They are appended to every shared key list, so they're masked in JSON in log messages
  and span attributes, in logged fields, and as route parameters in span paths (`_?` matches snake_case and
  camelCase).
- `env/otel-collector/masking.yaml`, copied from its example: value patterns, such as the products' phone number
  formats, as statements for `transform/mask-stack` and `blocked_values` for `redaction/stack`. It is merged over the
  shared config, after the shared masking.

`scripts/generate.sh` passes both to the Collector through `generated/otel-collector/compose.yml`. After changing
either, run `scripts/run-service.sh otel-collector prod`, and recreate the container if only `masking.yaml` changed.

## Running the server

```sh
scripts/run-all.sh prod          # everything, in order
scripts/run-service.sh <service> # one service
```

Before anything starts, a run checks the following, and changes nothing if one fails:

- `PRODUCTS` and the tokens, as above.
- Every service with a `.env.example` has `env/<service>/.env`.
- `env/backup-monitor/config.yaml` exists.
- In production, each data directory set in an env file exists and is owned by the container's user.
- In production, the endpoint's certificate has been issued. Dev puts a self-signed one in its place.

Untracked, per machine:

| File | Holds |
|---|---|
| `env/.env` | `PRODUCTS`, and `OTEL_MASK_EXTRA_KEYS` |
| `env/otel-collector/masking.yaml` | The Collector's own value patterns (optional) |
| `env/prometheus/.env` | Alertmanager's SMTP settings and recipient, Telegram, the uptime check's heartbeat URL and token, and the data directories `PROMETHEUS_DATA_DIR` and `ALERTMANAGER_DATA_DIR` |
| `env/opensearch/.env` | `OPENSEARCH_DATA_DIR` |
| `env/reverse-proxy/tokens.conf` | One `"Bearer <token>" <product>;` line per product |
| `env/backup-monitor/config.yaml` | The buckets the backup monitor lists, and how it judges them |
| `env/backup-monitor/.env` | One list-only key per bucket |

A product's own alert rules and dashboards go in two untracked folders, loaded besides the shared ones:
`env/prometheus/rules.d/*.yml` for Prometheus (names for outside services among them), and `env/perses/provisioning.d/dashboards/` for Perses. Recreate
Prometheus or Perses after changing them. A product's rules should keep its `product` label, as the shared ones do.

Data directories on a volume of their own: `opensearch/` owned by uid 1000, `prometheus/` and `alertmanager/` by uid
65534.

Config files are mounted one file at a time, so after `git pull` changes one, recreate the container that mounts it
(`docker compose -f <files> up -d --force-recreate <service>`).

## Backups

The backup monitor lists every bucket in `env/backup-monitor/config.yaml`, every 5 minutes by default. Every folder in a
bucket that directly holds files is one backup, found without being configured, so a backup added later is watched
from its first upload. For each, Prometheus gets the newest file's time and size and the size of the file before it,
labelled `bucket`, `folder` and `product`. The product is the folder's first path segment, or the product the
configuration maps that segment to.

| Alert | Fires when |
|---|---|
| `BackupOverdue` | a folder's newest file is older than its allowed age: 13 hours, or what a pattern in `max_age` gives it, such as 25 hours for daily backups |
| `BackupShrank` | a folder's newest file is under half the size of the one before it |
| `BackupMissing` | a backup in `expected` has no file in any bucket for 15 minutes |
| `DatabaseWithoutBackup` | a database container has run for an hour and `expected` doesn't name it |
| `RestoreTestOverdue` | the newest result of a restore test is older than its allowed age, or one in `expected` isn't there |
| `BackupScanFailing` | a bucket can't be listed for 30 minutes |
| `BackupMonitorDown` | Prometheus can't scrape the monitor for 15 minutes |

A backup made of many files spread over dated folders, such as one folder per month, goes in `groups`: every
subfolder of the shortest folder matching a pattern is then one backup, named after that folder. A new month's folder
joins it, and the old one never goes overdue. Its files are separate files, not successive copies, so a group gets no
size comparison; give it an allowed age in `max_age` that fits how often it receives files.

A backup that has never worked stores no file, so it can't be found. List every backup that must exist in `expected`, by
its folder, with the database container it is of as `<product>/<host>/<container>`. A database without a backup is listed
with the reason, in `no_backup`. Every running Postgres, MariaDB, MySQL, Percona and MongoDB container on a host with an
agent alerts until it is listed, so fill the list in before the first deploy. A host without an agent shows no
containers: list its backups, and its databases are watched only through them.

A folder that isn't a backup, or whose backups are retired, goes in `ignore`; until then it keeps alerting. Give the
monitor a key that may only list its bucket, through a bucket policy allowing `s3:ListBucket`, never the backup
sidecars' key: those can delete backups. Copy both files from `env/backup-monitor/`, then run
`scripts/run-service.sh backup-monitor prod`; after changing `config.yaml`, recreate the container.

A restore test that stores a file in `restore-test/<backup's folder>/` each time a backup passes is watched too, such as the
one in [spalx/backup-db](https://github.com/spalx/backup-db). Give `restore-test/*` its own age in `max_age`, and list each
result in `expected`, so a test that has never passed alerts.

Otherwise the monitor sees what was stored, not whether it restores, and a folder whose files are all deleted at once
alerts only if it is in `expected`.

## Outside services

Every HTTP call the products' services make to an outside host is watched, through the
`http_client_request_duration_seconds` metric OpenTelemetry's HTTP instrumentation reports. No host has to be
configured. A host counts as outside when its name has a dot and doesn't end in a number, so container names and IP
addresses are left out.

| Alert | Fires when |
|---|---|
| `OutsideServiceFailing` | over 3 calls from a product to a host failed the same way within 15 minutes, and they were over 20% of the calls to it; or, for a quiet host, at least 3 did within 6 hours and no call ended in any other way |
| `OutsideServiceSlow` | for 30 minutes, a host's average answer time over 30 minutes is over 1 second and over 3 times its usual, with at least 10 answers |

- **Kinds of failure:** `no answer` (a timeout, a connection error, or a body that never arrived), `server error` (5xx),
  `rate limited` (429) and `credentials refused` (401, 403), which needs over 50% of the calls, since some clients sign
  in again at every expired token. Any other answer is the service working. An error in the body of a 200 can't be seen
  here; a product's own rule has to count those.
- **Usual** is the median of the host's 30-minute averages over a week, or what the same time a day ago took if that was
  slower, so a daily batch doesn't alert. A host alerts as slow only once it has a day of history.
- **Names:** copy `env/prometheus/outside-services.yml.example` to `env/prometheus/rules.d/outside-services.yml` to give
  hosts the names the alerts and the dashboard show, and to leave out the server's own public hosts. Recreate
  Prometheus after changing it.
- **The Outside services dashboard** shows each host's success rate, answer time, usual answer time, calls and failed
  calls by kind.
- **A product's own rule** about the same outage can yield to this alert by reading `outside_calls:failing:share`
  `{product, server_address, outside_service, failure}`, which exists only while a host is failing.

## The endpoint's certificate

Point a DNS A record for the endpoint's host name, say `telemetry.example.com`, at the server; ports 80 and 443 must
be open.

1. **Issue it once,** before the proxy first starts. The script answers the challenge on port 80 itself, registers
   without an email address, and accepts Let's Encrypt's terms:

   ```sh
   scripts/issue-certificate.sh telemetry.example.com
   ```

2. **Renewal is automatic.** The `certbot` service renews it through the proxy's port 80 once it is within 30 days
   of expiry, trying twice a day, and nginx reloads every 12 hours.

Both live in the Docker volume `observability-letsencrypt`.

## Opening the UIs

They listen on the server's loopback only; open them over an SSH tunnel:

```sh
ssh -N -L 18080:127.0.0.1:8080 -L 15601:127.0.0.1:5601 -L 26686:127.0.0.1:16686 <user>@<server>
```

Perses is then at `localhost:18080`, OpenSearch Dashboards at `localhost:15601`, and the first product's Jaeger at
`localhost:26686` (the next products' at 16687, 16688, ... on the server). In Dashboards, filter logs by
`resource.product`, and search a log's attributes by their dotted path, such as `attributes.order_id`. They can't be
aggregated or compared as numbers; metrics belong in Prometheus.

## Running the agent on a product host

1. Clone this repository on the host.
2. Copy `agent/.env.example` to `agent/.env` and set the endpoint, the product's token, `HOST_NAME` (how the host is
   named in alerts and dashboards) and `AGENT_NETWORK` (the product's Docker network).
3. Create `/var/lib/node_exporter/textfile` on the host, empty is fine: node-exporter reads the `*.prom` files the
   host's own scripts write there, and logs an error on every scrape while the folder is missing. This server's own
   node-exporter reads the same folder on this server.
4. Run `docker compose up -d --build --wait` in `agent/`.

A host can add to the agent without changing this repository, in two untracked files beside `.env` (examples are
tracked):

- `agent/compose.override.yml`, which Docker Compose loads by itself, for further networks of the product's, such as
  the one its exporters are on;
- `agent/extra.yaml`, a Collector config merged after the agent's, for further scrape jobs, such as the product's
  database or queue exporters. Add receivers and pipelines of your own; lists replace, they don't merge.

On the product's network the agent is `otel-collector`: the product's services send OTLP to
`http://otel-collector:4318`, and its other containers log through Docker's `fluentd` driver to `127.0.0.1:24224` with
`fluentd-async`. While the server is unreachable, the agent queues on disk, up to 1 GB and 2 hours, and sends in order
once it answers.

The host's network metrics, here and on the server, count the host's own interfaces and connections, as its
`/proc/1/net` does. Containers' `veth` interfaces are left out (cAdvisor reports each container's traffic), and
connection tracking isn't reported, since the exporter can read only its own container's. The exporter's port is open
only on the agent's private network.

## What runs in the containers

The agent, and this server through its own Prometheus files, run Falco (`agent/falco/`): it watches every process that
starts in the host's containers, and only watches, never blocks. It needs a kernel with BTF (`/sys/kernel/btf/vmlinux`),
which every Ubuntu kernel since 20.10 has, and no kernel module.

- **Rules:** Falco's stock rules, and ours in `agent/falco/rules.yaml`: a shell or a download tool (`sh`, `curl`, `wget`,
  `nc`...) started by a container's own program, such as a web server. What Docker starts from outside, `docker exec`
  and health checks, doesn't count, nor what a scheduler (`crond`, `supercronic`) starts. Only critical rules are loaded. The stock "Drop and execute new binary in container" covers a program run that
  wasn't in the image.
- **Each match** is a log line (JSON) sent to the agent like any container's output, with the container, command line
  and parent. **Its counter** is `falcosecurity_falco_rules_matches_total{rule_name}`, scraped as job `falco`; a rule's
  counter appears at its first match.
- **Normal work that matches** is excluded in `agent/falco/rules.yaml`, by container and command, never by turning the
  rule off:
  - While an image is built, every shell, and the programs it has just installed or compiled. A build step is told by
    its container ID, `system.slice`, which is how Falco reports it on a host whose Docker uses systemd cgroups.
  - When a container starts through `pnpm` or `npm`, the shells the package manager itself starts, unless a Node program
    started the package manager. What the started program runs still counts.
  - The check a native Node package runs when it is installed as a container starts, and `tar` starting `gzip`.

  Any other shell a web container's program starts still matches, and so does a build step's program run from `/tmp`.

## SSH logins

Each host's agent, and this server's own Collector, read the host's `/var/log/auth.log` (`agent/ssh-logins.yaml`) and
send every SSH login result: a login, a failed attempt, and an attempt for a user that doesn't exist. Every other line
stays on the host. A copy here survives a host whose own file is deleted.

- **Each record** has `service.name` `sshd`, the host's name, the line's own time, and the attributes `ssh.result`
  (`accepted`, `failed` or `invalid_user`), `user.name`, `source.address`, `source.port` and, where the line names one,
  `ssh.method`. The line itself is the body. Addresses are kept as written: logins over SSH come from staff and from
  attackers, and the copy is for tracing an attacker.
- **Reading the file:** `/var/log` is mounted read-only, and the Collector reads `auth.log` as group 4, `adm` on Ubuntu,
  never as root. It starts at the file's end, so history isn't sent. The agent remembers its place across restarts;
  this server's Collector starts at the end again after a restart, while its own file keeps those lines.
- **A host's `extra.yaml`** that replaces the agent's `logs` pipeline must keep `file_log/ssh` among its receivers.

To find one address's logins on every host, open OpenSearch Dashboards (see Opening the UIs), choose the `otel-logs-*`
index pattern in Discover, set the time range, and search:

```
resource.service.name:sshd and attributes.source.address:"203.0.113.9"
```

Add `and attributes.ssh.result:accepted` for its successful logins only; `resource.host.name` and `resource.product`
show where each one was.

## Answers to probed paths

Scanners ask every public site for a leaked secrets file, a repository or a development server's files. The Collector
counts what the reverse proxies answered with success (`infra/docker/otel-collector/probe-answers.yaml`):
`http_server_edge_probe_answers_total{product, host, path_kind, status, bytes}`.

- **`path_kind`** is `/.env`, `/.git/`, `/@fs/`, `/@id/` or `/__vite-browser-external`, never the path itself: whoever
  scans chooses the path. The access log has it (`attributes.path` in OpenSearch Dashboards).
- **Fallback pages:** many sites answer any unknown path with one page and status 200. They answer `/@vite/client` with
  it too, which is counted as a `path_kind` of its own, so checking that path every few minutes from outside keeps the
  page's size known. An answer of another size is a real one; a server's own rule can alert on it. An admin panel under
  `/admin/` often has a fallback page of its own: check `/admin/@vite/client` as well.
- **Samples:** the counter has one only when a request arrives. Ask which were seen (`count_over_time`), not how much
  they grew.
- **Its test:** `infra/docker/otel-collector/test/probe-answers.test.sh`.

## Updating the shared services

`scripts/update-subtrees.sh` pulls each from its repository. They are changed there, never here.
