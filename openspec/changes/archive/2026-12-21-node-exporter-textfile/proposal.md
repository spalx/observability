## Why

A host sometimes knows something only its own scripts can measure, such as which networks log in to it over SSH. The
agent's node-exporter can read metrics files a host writes, but only when its textfile collector is pointed at a
folder; today it isn't, on the agents or on this server.

## What Changes

- The agent's node-exporter, and this server's own, read `/var/lib/node_exporter/textfile` on the host through its root
  (`--collector.textfile.directory=/host/var/lib/node_exporter/textfile`).
- The README says to create that folder before the agent starts, since node-exporter logs an error on every scrape
  while it is missing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `host-agent`: a host's own metrics files reach this server with its host metrics.

## Impact

- `agent/compose.yml` and `infra/docker/prometheus/compose.yml`, which repeats the shared node-exporter command with
  the flag added, as it does for Prometheus. No shared service changes.
- Each host: the folder created, then node-exporter recreated. Nothing else restarts.
