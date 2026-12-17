## ADDED Requirements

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
