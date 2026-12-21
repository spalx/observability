## ADDED Requirements

### Requirement: A host's own metrics files are read
The agent's node-exporter, and this server's own, SHALL read every `*.prom` file in the host's
`/var/lib/node_exporter/textfile`, and their metrics SHALL reach this server labelled as the host's other metrics.

#### Scenario: A script writes a metrics file
- **WHEN** a script on a host writes `/var/lib/node_exporter/textfile/logins.prom` with a gauge
- **THEN** that gauge reaches this server with the host's `product` and `instance`

#### Scenario: A file being written
- **WHEN** a script writes `logins.prom.tmp` and then renames it
- **THEN** only the renamed file is read
