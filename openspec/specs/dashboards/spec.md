# dashboards Specification

## Purpose
TBD - created by archiving change eng-1204-central-observability-server. Update Purpose after archive.

## Requirements

### Requirement: Dashboards filter by product
The server SHALL provision the shared Perses dashboards. Each dashboard SHALL have a `Product` variable over the
`product` label, which filters every panel, before its other variables. The `Host` and `Service` variables SHALL offer
only the selected product's values.

#### Scenario: Looking at Hoam's host
- **WHEN** someone opens the Host dashboard and picks `hoam`
- **THEN** the `Host` picker offers only Hoam's hosts, and the panels show only Hoam's series

### Requirement: The UIs are reached only over an SSH tunnel
Perses, OpenSearch Dashboards and every product's Jaeger UI SHALL listen only on the server's loopback. They SHALL be
reached over an SSH tunnel. Each product's Jaeger UI SHALL have its own fixed loopback port, written in the repo's
documentation.

#### Scenario: From the internet
- **WHEN** someone requests the server's address on Perses's port
- **THEN** the connection is refused
