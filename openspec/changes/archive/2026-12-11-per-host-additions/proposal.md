## Why

A product with more than one Docker network, or with its own exporters, can't send everything through the agent: the
agent joins one network and scrapes only node-exporter and cAdvisor. A product with its own alert rules or
dashboards has nowhere to put them on the server. Both are specific to one deployment, so they can't live in this
repository.

## What Changes

- On a product host, the agent takes an untracked `agent/compose.override.yml`, which Docker Compose loads by itself,
  to join further networks, and an untracked `agent/extra.yaml`, a Collector config merged over the agent's own, for
  further scrape jobs. Examples of both are tracked.
- On the server, Prometheus loads every rule file in the untracked `env/prometheus/rules.d/`, and Perses provisions
  every dashboard in the untracked `env/perses/provisioning.d/`. Both folders are tracked empty; their files never
  are.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `host-agent`: a host adds networks and scrape jobs of its own.
- `alerting`: a server adds its products' own rules. Its products' own dashboards come with it.

## Impact

`agent/`, `infra/docker/prometheus/`, `infra/docker/perses/`, `env/`, `.gitignore`, the README and CI.
