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

### Requirement: A host adds networks and scrape jobs of its own
A product host SHALL be able to give the agent further Docker networks in an untracked `agent/compose.override.yml`,
and further scrape jobs, receivers and pipelines in an untracked `agent/extra.yaml`, a Collector config merged after
the agent's own. A host without them SHALL run the agent as before. Metrics from extra scrape jobs SHALL be pushed
like the agent's own.

#### Scenario: A product's database exporters
- **WHEN** a host's `extra.yaml` scrapes `db-exporter:9187` on a network its `compose.override.yml` joins
- **THEN** the server has the exporter's `pg_up` with the host's product and the job's labels

#### Scenario: A host with no additions
- **WHEN** neither file exists
- **THEN** the agent starts with only its own config and networks

### Requirement: A host's network metrics are the host's own
The network metrics the agent reports SHALL be those of the host's own network namespace, never of a container's: its
interfaces' traffic, its TCP, UDP and IP counters, its sockets and its neighbours. A network metric that can only be
read for a container SHALL NOT be reported. The interfaces that Docker makes for single containers SHALL be left out.
node-exporter SHALL be reachable only on the agent's private Docker network, and its port SHALL NOT be published on
the host.

#### Scenario: The host retransmits handshakes
- **WHEN** connections opened from the host get no answer, and `TCPSynRetrans` in the host's `/proc/1/net/netstat` rises
- **THEN** `node_netstat_TcpExt_TCPSynRetrans` for that host rises by the same amount

#### Scenario: The host's traffic
- **WHEN** the host's network card has received 60 GB since boot
- **THEN** `node_network_receive_bytes_total` for that card is 60 GB, and the Host dashboard's Network panel shows its
  rate

#### Scenario: From outside the agent's network
- **WHEN** someone requests port 9100 on any of the host's addresses
- **THEN** the connection is refused

### Requirement: A host's own metrics files are read
The agent's node-exporter, and this server's own, SHALL read every `*.prom` file in the host's
`/var/lib/node_exporter/textfile`, and their metrics SHALL reach this server labelled as the host's other metrics.

#### Scenario: A script writes a metrics file
- **WHEN** a script on a host writes `/var/lib/node_exporter/textfile/logins.prom` with a gauge
- **THEN** that gauge reaches this server with the host's `product` and `instance`

#### Scenario: A file being written
- **WHEN** a script writes `logins.prom.tmp` and then renames it
- **THEN** only the renamed file is read

### Requirement: What runs in a host's containers reaches this server
The agent, and this server, SHALL run Falco with its stock rules and `agent/falco/rules.yaml`. A rule SHALL match a
shell or download tool started by a container's own program; one started from outside the container (`docker exec`, a
health check) SHALL NOT. Each match SHALL reach this server as a log line with the container, command line and parent,
and each rule's match count as `falcosecurity_falco_rules_matches_total` with the host's `product` and `instance`.

#### Scenario: A web server starts a shell
- **WHEN** a Node process in a container starts `sh -c id`
- **THEN** the rule matches, the log line reaches this server, and the rule's counter appears with the host's labels

#### Scenario: A health check
- **WHEN** a container's health check runs `sh -c pg_isready`
- **THEN** nothing matches
