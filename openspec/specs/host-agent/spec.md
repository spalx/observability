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
health check) SHALL NOT, nor SHALL routine work excluded in `agent/falco/rules.yaml` by where it runs, its parent or
its command. Each match SHALL reach this server as a log line with the container, command line and parent,
and each rule's match count as `falcosecurity_falco_rules_matches_total` with the host's `product` and `instance`.

#### Scenario: A web server starts a shell
- **WHEN** a Node process in a container starts `sh -c id`
- **THEN** the rule matches, the log line reaches this server, and the rule's counter appears with the host's labels

#### Scenario: A health check
- **WHEN** a container's health check runs `sh -c pg_isready`
- **THEN** nothing matches

#### Scenario: An image is built on the host
- **WHEN** a build step starts a shell with any build tool, or runs a program it has just installed or compiled outside
  a temporary folder
- **THEN** nothing matches

#### Scenario: A deployed container starts
- **WHEN** a container's start command is `pnpm run start` or `npm run start`, or a shell that runs `pnpm` commands
- **THEN** nothing matches

#### Scenario: A container installs its packages as it starts
- **WHEN** `pnpm` installs packages in a running container and one of their install scripts runs a downloaded program
- **THEN** the package manager's own shells don't match, and the downloaded program does

#### Scenario: A broken-into program that a package manager started
- **WHEN** the Node process that `pnpm run start` started runs `sh -c id`, or starts `pnpm` or `npm` to run a command
- **THEN** the rule matches

#### Scenario: A build step runs an unknown program
- **WHEN** a build step runs a new program from `/tmp`
- **THEN** the stock rule matches

#### Scenario: A build tool in a running container
- **WHEN** `make`, `php` or `git` starts a shell in a running container
- **THEN** the rule matches

#### Scenario: A one-off container
- **WHEN** a Node process in a `docker compose run` container starts `sh -c id`
- **THEN** the rule matches

### Requirement: Every host's SSH login results reach this server
The agent SHALL read the host's `/var/log/auth.log` and send each SSH login result to this server within a minute: a
line from `sshd` or `sshd-session` starting `Accepted `, `Failed ` or `Invalid user `. Each record SHALL have
`service.name` `sshd`, the host's name, the line's own time, and the attributes `ssh.result` (`accepted`, `failed` or
`invalid_user`), `user.name`, `source.address` and `source.port`, with `ssh.method` where the line names one. The
address SHALL be kept as written. Every other line SHALL stay on the host. The agent SHALL read the file read-only,
SHALL NOT run as root to do so, and SHALL start at the file's end and remember how far it read across restarts. This
server SHALL read its own `auth.log` the same way, into its own index, starting at the file's end again after its Collector
restarts.

#### Scenario: A staff login
- **WHEN** someone logs in to alpha-prod with a key from `198.51.100.7`
- **THEN** alpha's index has a record with `service.name` `sshd`, `host.name` `alpha-prod`, `ssh.result` `accepted`,
  `source.address` `198.51.100.7` and `ssh.method` `publickey`

#### Scenario: A scanner's attempt
- **WHEN** `203.0.113.9` tries the user `admin`, which doesn't exist on alpha-prod
- **THEN** alpha's index has a record with `ssh.result` `invalid_user`, `user.name` `admin` and `source.address`
  `203.0.113.9`

#### Scenario: Other lines
- **WHEN** a session is opened or `sudo` runs on alpha-prod
- **THEN** nothing about it reaches this server

#### Scenario: The agent restarts
- **WHEN** the agent is restarted after logins were sent
- **THEN** those logins are not sent again, and logins made while it was down are sent once it is back

#### Scenario: Older hosts' format
- **WHEN** a host writes `Dec 21 20:45:07 host sshd[146637]: Accepted publickey for …`
- **THEN** the record's time is 21 December 20:45:07 UTC of the current year
