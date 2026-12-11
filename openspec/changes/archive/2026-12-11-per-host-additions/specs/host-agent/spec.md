## ADDED Requirements

### Requirement: A host adds networks and scrape jobs of its own
A product host SHALL be able to give the agent further Docker networks in an untracked `agent/compose.override.yml`,
and further scrape jobs, receivers and pipelines in an untracked `agent/extra.yaml`, a Collector config merged after
the agent's own. A host without them SHALL run the agent as before. Metrics from extra scrape jobs SHALL be pushed
like the agent's own.

#### Scenario: A product's database exporters
- **WHEN** a host's `extra.yaml` scrapes `db-exporter:9187` on a network its `compose.override.yml` joins
- **THEN** the server has the exporter's `pg_up` with the host's product and the job's labels

#### Scenario: A host with no additions
- **WHEN** neither file exists
- **THEN** the agent starts with only its own config and networks
