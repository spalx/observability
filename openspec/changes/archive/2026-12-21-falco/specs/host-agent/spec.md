## ADDED Requirements

### Requirement: What runs in a host's containers reaches this server
The agent, and this server, SHALL run Falco with its stock rules and `agent/falco/rules.yaml`. A rule SHALL match a
shell or download tool started by a container's own program; one started from outside the container (`docker exec`, a
health check) SHALL NOT. Each match SHALL reach this server as a log line with the container, command line and parent,
and each rule's match count as `falcosecurity_falco_rules_matches_total` with the host's `product` and `instance`.

#### Scenario: A web server starts a shell
- **WHEN** a Node process in a container starts `sh -c id`
- **THEN** the rule matches, the log line reaches this server, and the rule's counter appears with the host's labels

#### Scenario: A health check
- **WHEN** a container's health check runs `sh -c pg_isready`
- **THEN** nothing matches
