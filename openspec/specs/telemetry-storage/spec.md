# telemetry-storage Specification

## Purpose
Each product's logs and traces are kept apart, masked, with retention per product; metrics carry their product.

## Requirements

### Requirement: Each product's logs are kept apart, masked, for 30 days or 10 GiB
The Collector SHALL write each product's logs to that product's own daily indices, `otel-logs-<product>-YYYY.MM.DD`.
Before writing, it SHALL mask them the same way the shared Collector masks forwarded logs. Personal data is masked,
query strings are cut, and access log lines that aren't JSON are dropped. Each product's logs SHALL be kept 30 days, or
until they reach its log cap, and then the product's oldest indices are deleted first. Reaching one product's cap SHALL
never delete another product's indices. A product's log cap SHALL be 10 GiB unless `LOG_CAPS_GIB` in `env/.env` names the
product with another whole number of GiB, from 1 to 1000. Generating the configuration SHALL fail, naming the pair and
leaving the last one in place, when `LOG_CAPS_GIB` names a product that isn't in `PRODUCTS` or gives a size outside that
range. A changed age or cap SHALL apply to the logs already stored.

#### Scenario: An alpha log line holding an email address
- **WHEN** an alpha service logs a line holding an email address
- **THEN** it is stored in `otel-logs-alpha-<today>` with `[EMAIL]` in place of the address

#### Scenario: One product fills its cap
- **WHEN** one product's logs pass its log cap
- **THEN** that product's oldest index is deleted, and every other product's log indices are untouched

#### Scenario: One product with a bigger cap
- **WHEN** `PRODUCTS="alpha beta"` and `LOG_CAPS_GIB="alpha=35"`
- **THEN** alpha's logs are kept until they reach 35 GiB, and beta's until they reach 10 GiB

#### Scenario: A server moves from a shorter age
- **WHEN** a server that kept logs 14 days starts with this configuration
- **THEN** its 13-day-old indices are kept until they are 30 days old

### Requirement: Each product's traces are kept apart, masked, for 7 days or 10 GiB
Each product SHALL have its own Jaeger, which stores its traces under the product's own index prefix,
`<product>-jaeger-span-*` and `<product>-jaeger-service-*`. The Collector SHALL mask spans the same way the shared
Collector does before sending them. Each product's traces SHALL be kept 7 days, or until they reach its trace cap,
without deleting another product's traces. A product's trace cap SHALL be 10 GiB unless `TRACE_CAPS_GIB` in
`env/.env` names the product with another whole number of GiB, from 1 to 1000. Generating the configuration SHALL fail,
naming the pair, when `TRACE_CAPS_GIB` names a product that isn't in `PRODUCTS` or gives a size outside that range.

#### Scenario: An alpha trace
- **WHEN** an alpha service sends a span whose URL holds a query string
- **THEN** alpha's Jaeger shows the span without the query string, and no other product's Jaeger shows it

#### Scenario: One product with a bigger cap
- **WHEN** `PRODUCTS="alpha beta"` and `TRACE_CAPS_GIB="alpha=40"`
- **THEN** alpha's traces are kept until they reach 40 GiB, and beta's until they reach 10 GiB

#### Scenario: A cap for a product the server doesn't receive
- **WHEN** `TRACE_CAPS_GIB="gamma=40"` and gamma isn't in `PRODUCTS`
- **THEN** generating the configuration fails and names `gamma=40`

### Requirement: Metrics carry their product and are kept 30 days
Prometheus SHALL store every pushed metric with its `product` label. Metrics SHALL be kept 30 days. The total SHALL
also be capped at 30 GB, a limit every product shares, and an alert SHALL fire before that cap is reached.

#### Scenario: An alpha host metric
- **WHEN** alpha's agent pushes `node_filesystem_avail_bytes` from the host it calls `alpha-prod`
- **THEN** Prometheus has `node_filesystem_avail_bytes{product="alpha", instance="alpha-prod"}`

### Requirement: The server's data lives on its volume
OpenSearch, Prometheus and Alertmanager SHALL keep their data in directories on the server's attached volume, not on
its root disk. A production run SHALL refuse to start while a data directory is missing or owned by the wrong user.

#### Scenario: The volume isn't mounted
- **WHEN** the run script starts in production and OpenSearch's data directory doesn't exist
- **THEN** it starts nothing, and names the directory

### Requirement: The server reports on itself
The server's own host, containers and observability services SHALL be measured like a product host, with
`product="observability"` and `instance="observability"`. Its network metrics SHALL be the server's own, never a
container's, as a product host's are. Its reverse proxy's access and error logs SHALL go to its own
Collector, and be stored under the same product, 30 days or 10 GiB. The observability services themselves SHALL keep
logging to Docker's capped `json-file`, so a stopped Collector never hides why it stopped.

#### Scenario: The server's own disk
- **WHEN** the server's volume fills past the host disk alert's threshold
- **THEN** the alert fires with `product="observability"`

#### Scenario: The server's own traffic
- **WHEN** the products' hosts push to the server
- **THEN** `node_network_receive_bytes_total{instance="observability"}` for its network card counts what they pushed

### Requirement: A log's attributes never make OpenSearch refuse it
Every log index SHALL store a log's attributes as one `flat_object` field, so that two lines that give the same
attribute different types are both stored. The attributes' keys SHALL stay searchable by their dotted path. The
template SHALL be in place before the first log index of a day is created, and SHALL keep the log indices without
replicas.

#### Scenario: One attribute, two types
- **WHEN** a product logs `candidate` as `3` in one line and as `anthropic:claude-sonnet-5-5:medium` in another
- **THEN** both lines are stored, and the Collector drops nothing

#### Scenario: Searching an attribute
- **WHEN** someone searches the log indices for `attributes.candidate` equal to `anthropic:claude-sonnet-5-5:medium`
- **THEN** that line is found
