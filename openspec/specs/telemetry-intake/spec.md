# telemetry-intake Specification

## Purpose
One HTTPS endpoint receives every product's telemetry, accepts only a product's token, and labels what it accepts with that product.

## Requirements

### Requirement: One HTTPS endpoint receives every product's telemetry
The server SHALL receive traces, metrics and logs over OTLP/HTTP at `/v1/traces`, `/v1/metrics` and `/v1/logs` on one
host name, directly over TLS with a publicly trusted certificate. It SHALL accept only `POST` on those paths and SHALL
answer `404` to everything else. It SHALL accept a batch of up to 16 MB. On port 80 it SHALL serve only Let's
Encrypt's HTTP challenge, and answer `404` to everything else.

#### Scenario: A product pushes traces
- **WHEN** a product's agent posts an OTLP trace batch to `/v1/traces` with its token
- **THEN** the batch is accepted, and the traces can be found in that product's Jaeger

#### Scenario: Any other path
- **WHEN** someone requests `/` or `GET /v1/logs` on the endpoint
- **THEN** the answer is `404` or `405`, and nothing reaches the Collector

#### Scenario: Plain HTTP
- **WHEN** someone requests `http://<host>/v1/logs` on port 80
- **THEN** the answer is `404`, and nothing reaches the Collector

### Requirement: Each product pushes with its own token, which decides its product label
Each product SHALL have its own bearer token. The endpoint SHALL refuse a push whose token belongs to no product with
`401`, before it reaches the Collector. Every trace, metric and log the endpoint accepts SHALL carry the resource
attribute `product` with the name of the product the token belongs to. A `product` value the sender set SHALL be
overwritten. The tokens SHALL live only in the server's untracked configuration and in each agent's untracked env file.

#### Scenario: A push without a known token
- **WHEN** someone posts OTLP data without a token, or with a token no product has
- **THEN** it is refused with `401`, and nothing reaches Prometheus, Jaeger or OpenSearch

#### Scenario: A sender claims another product
- **WHEN** alpha's agent pushes a metric whose resource says `product=beta`
- **THEN** Prometheus stores it with `product="alpha"`

### Requirement: The server refuses to start with an example token
A production run SHALL refuse to start anything while the token configuration still holds the example token or holds
the same token for two products, and SHALL name the file.

#### Scenario: The example token left in place
- **WHEN** the run script starts in production with the example token still in the token configuration
- **THEN** it starts nothing, and names the file

### Requirement: The endpoint's certificate renews itself
The endpoint's certificate SHALL come from Let's Encrypt, issued once with `scripts/issue-certificate.sh <host>`, and
SHALL be renewed by a certbot container beside the proxy, which tries twice a day and renews within 30 days of
expiry. The proxy SHALL reload its certificate at least every 12 hours. A production run SHALL refuse to start while
no certificate has been issued, and SHALL say how to issue one.

#### Scenario: A certificate near expiry
- **WHEN** the certificate has less than 30 days left
- **THEN** certbot renews it through the proxy's port 80, and within 12 hours the proxy serves the new one

#### Scenario: A first run without a certificate
- **WHEN** `scripts/run-all.sh prod` runs before any certificate was issued
- **THEN** it starts nothing, and names `scripts/issue-certificate.sh`

### Requirement: One product's flood of requests doesn't reach the others
The endpoint SHALL accept at most 20 requests a second from each product, counted by the product its token belongs
to, with bursts of up to 200. Requests past that SHALL be refused with `429` before they reach the Collector, and
SHALL NOT count against any other product.

#### Scenario: An agent stuck in a loop
- **WHEN** alpha's agent sends 300 pushes at once
- **THEN** about 200 are accepted and the rest are refused with `429`, while beta's pushes are all accepted

#### Scenario: Back under the limit
- **WHEN** alpha stops for a few seconds and then pushes again
- **THEN** its push is accepted
