## MODIFIED Requirements

### Requirement: The server reports on itself
The server's own host, containers and observability services SHALL be measured like a product host, with
`product="observability"` and `instance="observability"`. Its network metrics SHALL be the server's own, never a
container's, as a product host's are. Its reverse proxy's access and error logs SHALL go to its own
Collector, and be stored under the same product, 7 days or 2 GiB. The observability services themselves SHALL keep
logging to Docker's capped `json-file`, so a stopped Collector never hides why it stopped.

#### Scenario: The server's own disk
- **WHEN** the server's volume fills past the host disk alert's threshold
- **THEN** the alert fires with `product="observability"`

#### Scenario: The server's own traffic
- **WHEN** the products' hosts push to the server
- **THEN** `node_network_receive_bytes_total{instance="observability"}` for its network card counts what they pushed
