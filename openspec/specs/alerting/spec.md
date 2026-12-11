# alerting Specification

## Purpose
Every product's alerts name their product, reach email and Telegram, and the server itself is watched from outside.

## Requirements

### Requirement: Alerts name their product
The server SHALL evaluate the shared alert rules on every product's metrics. Every alert SHALL carry the `product` label
of the metrics it fired on. Alertmanager SHALL group alerts by product, so one notification never mixes products. Each
email and Telegram message SHALL show the product in its subject or first line. Email SHALL go to the address in the
server's untracked configuration. Critical alerts SHALL also go to Telegram.

#### Scenario: A full disk on alpha's host
- **WHEN** alpha's host disk fills past the host disk alert's threshold
- **THEN** an email arrives whose subject names `alpha` and `HostDiskFull`

### Requirement: A product host that stops reporting alerts
When a host that reported in the last day hasn't reported for 5 minutes, a critical alert SHALL fire naming its product
and host.

#### Scenario: alpha's agent stops
- **WHEN** the agent on alpha's host is stopped for 6 minutes
- **THEN** `HostSilent` fires with `product="alpha"` and `instance="alpha-prod"`, by email and Telegram

### Requirement: The server is watched from outside
The uptime monitor SHALL check the endpoint's health over HTTPS. It SHALL also expect the server's Alertmanager
heartbeat, and alert when either stops. The heartbeat SHALL reach the uptime monitor only while Prometheus evaluates
rules and Alertmanager sends.

#### Scenario: The server goes down
- **WHEN** the server stops answering
- **THEN** the uptime monitor alerts by email within its check interval

#### Scenario: Prometheus stops evaluating rules
- **WHEN** Prometheus is stopped but the server is up
- **THEN** the heartbeat stops, and the uptime monitor alerts

### Requirement: A server adds its products' own rules and dashboards
Prometheus SHALL load every rule file in the server's untracked `env/prometheus/rules.d/`, besides the shared rules
and the server's own. Perses SHALL provision every dashboard in the untracked `env/perses/provisioning.d/`. With the
folders empty, the server SHALL run as before. A product's own rules SHALL keep its `product` label like the shared
ones.

#### Scenario: A product's business alerts
- **WHEN** `env/prometheus/rules.d/` holds a product's rule file and Prometheus is recreated
- **THEN** Prometheus evaluates its rules, and an alert from them names the product

#### Scenario: A product's dashboard
- **WHEN** `env/perses/provisioning.d/dashboards/` holds a dashboard and Perses is recreated
- **THEN** the dashboard is listed in Perses beside the shared ones
