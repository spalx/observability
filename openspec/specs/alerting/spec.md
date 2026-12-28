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

### Requirement: An outside service that fails alerts
Prometheus SHALL fire `OutsideServiceFailing`, a warning, per product, outside host and kind of failure, when within
15 minutes over 3 calls to the host failed that way and they were over 20% of the calls to it. A refused credential
SHALL need over 50%. It SHALL also fire when at least 3 calls failed that way within 6 hours and no call to the host
ended in any other way. The kinds SHALL be: no answer (a timeout, a connection error or a body that never arrived),
server error (5xx), rate limited (429) and credentials refused (401, 403). Any other answer SHALL NOT count as a
failure. The rules SHALL name no service, and SHALL leave out host names with no dot, IP addresses, and hosts the
server names as its own.

#### Scenario: A gateway stops answering
- **WHEN** 5 of alpha's 10 calls to `api.pay.example` time out within 15 minutes
- **THEN** `OutsideServiceFailing` fires for alpha and that host, with the kind `no answer`

#### Scenario: A few failures on a busy service
- **WHEN** 5 of 1,000 calls to a host fail within 15 minutes
- **THEN** it doesn't fire

#### Scenario: A quiet service
- **WHEN** a host gets 3 calls in 6 hours and all get a 503
- **THEN** it fires, and it resolves once a call is answered

#### Scenario: One failure on a quiet service
- **WHEN** a host's only call in 6 hours fails
- **THEN** it doesn't fire

#### Scenario: Normal answers
- **WHEN** every call to a host is answered 200, 404 or 422, whatever its body says
- **THEN** it doesn't fire

#### Scenario: Signing in again
- **WHEN** a quarter of the calls to a host get a 401 and the rest succeed
- **THEN** it doesn't fire

#### Scenario: A product's own services
- **WHEN** every call to `orders`, `10.0.0.5` or a host the server names as its own fails
- **THEN** it doesn't fire

### Requirement: An outside service that slows down alerts
Prometheus SHALL fire `OutsideServiceSlow`, a warning, per product and outside host, when for 30 minutes the host's
average answer time over 30 minutes is over 1 second and over 3 times its usual, with at least 10 answered calls in
the 30 minutes. Usual SHALL be the greater of the median of that average over the week ending a day ago, and its
highest value between 23 and 25 hours ago. A host with no average from over a day ago SHALL NOT fire. A host for which
`OutsideServiceFailing` holds for the same product SHALL NOT fire. Calls that got no answer SHALL NOT count.

#### Scenario: A service slows down
- **WHEN** a host that usually answers in 0.2 seconds takes 2 seconds for an hour
- **THEN** `OutsideServiceSlow` fires, naming the product, the average and the usual

#### Scenario: A short slowdown
- **WHEN** a host's average is over 1 second and over 3 times its usual for 20 minutes, then back to usual
- **THEN** it doesn't fire

#### Scenario: A daily batch
- **WHEN** a host takes 20 seconds during a batch that runs at the same time every day, and 3 seconds otherwise
- **THEN** it doesn't fire

#### Scenario: Too few calls
- **WHEN** 5 calls in 30 minutes each take 10 times the usual
- **THEN** it doesn't fire

### Requirement: Alerts about an outside service name it
Both alerts SHALL carry the labels `product`, `server_address` and `outside_service`. `outside_service` SHALL be the
name the server's untracked rules give the host in `outside_service_info`, or the host itself. The summary SHALL name
the service, the product, and the kind of failure or the average and usual times.

#### Scenario: A named host
- **WHEN** the server names `api.pay.example` "Example Pay" and it fails for alpha
- **THEN** the email's summary names Example Pay, alpha and the kind of failure

#### Scenario: An unnamed host
- **WHEN** a host with no name fails
- **THEN** the alert fires with the host as the service's name

### Requirement: Answers to the paths scanners probe are counted
The server SHALL count each request a reverse proxy answered with a 2xx status and content, to a path that contains
`/.env`, `/.git/`, `/@fs/`, `/@id/` or `/__vite-browser-external`, or that is `/@vite/client` or
`/admin/@vite/client`, as `http_server_edge_probe_answers_total` with the labels `product`, `host`, `path_kind`,
`status` and `bytes`. `path_kind` SHALL be the matched one of these, `/@vite/client` for both of the last two, and never
the request's own path. Answers to `HEAD` requests, errors, redirects and answers without content SHALL NOT be counted.
The counts SHALL be made from the masked records.

#### Scenario: A secrets file is served
- **WHEN** alpha's proxy answers `/api/.env.local` on `shop.example.com` with status 200 and 1,204 bytes
- **THEN** `http_server_edge_probe_answers_total{product="alpha", host="shop.example.com", path_kind="/.env",
  status="200", bytes="1204"}` counts it

#### Scenario: An admin panel's fallback page
- **WHEN** a site answers both `/admin/@vite/client` and `/admin/.env` with its admin page of 1,070 bytes
- **THEN** both are counted with `bytes="1070"`, the first with `path_kind="/@vite/client"`, so a rule can tell that
  the second is no real answer

#### Scenario: Scans that find nothing
- **WHEN** a scanner asks for a thousand different `/.env` paths and each gets a 404
- **THEN** no series is made

#### Scenario: A look-alike path
- **WHEN** a request for `/.environment` or `/.gitignore` is answered with status 200
- **THEN** it is not counted
