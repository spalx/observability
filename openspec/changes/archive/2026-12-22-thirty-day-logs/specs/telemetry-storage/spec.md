## RENAMED Requirements

- FROM: `### Requirement: Each product's logs are kept apart, masked, for 14 days or 15 GiB`
- TO: `### Requirement: Each product's logs are kept apart, masked, for 30 days or 10 GiB`

## MODIFIED Requirements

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
