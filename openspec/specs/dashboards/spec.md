# dashboards Specification

## Purpose
Perses dashboards filter by product, and the UIs are reached only over an SSH tunnel.

## Requirements

### Requirement: Dashboards filter by product
The server SHALL provision the shared Perses dashboards. Each dashboard SHALL have a `Product` variable over the
`product` label, which filters every panel, before its other variables. The `Host` and `Service` variables SHALL offer
only the selected product's values.

#### Scenario: Looking at alpha's host
- **WHEN** someone opens the Host dashboard and picks `alpha`
- **THEN** the `Host` picker offers only alpha's hosts, and the panels show only alpha's series

### Requirement: The UIs are reached only over an SSH tunnel
Perses, OpenSearch Dashboards and every product's Jaeger UI SHALL listen only on the server's loopback. They SHALL be
reached over an SSH tunnel. Each product's Jaeger UI SHALL have its own fixed loopback port, written in the repo's
documentation.

#### Scenario: From the internet
- **WHEN** someone requests the server's address on Perses's port
- **THEN** the connection is refused

### Requirement: A dashboard shows the outside services
The server SHALL provision an Outside services dashboard beside the shared ones. It SHALL filter by product, then by
service, and show per outside host: the share of calls that succeeded, the average answer time beside the usual one,
calls per minute, and failed calls by kind. It SHALL use the alerts' own definitions and names, and leave out the same
hosts.

#### Scenario: Is the gateway failing?
- **WHEN** half of alpha's calls to a named service time out, and someone picks alpha
- **THEN** that service's success rate shows about 50%, and its failed calls show `no answer`

#### Scenario: A product's own services
- **WHEN** someone opens the dashboard
- **THEN** no panel shows calls between a product's own services
