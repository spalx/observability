## Why

A host's monitoring sees its load, but not what runs inside its containers. A web server that starts a shell, or a
container that downloads and runs a program, is how a break-in through an application looks, and nothing here sees it.

## What Changes

- The agent runs Falco (modern eBPF driver, privileged, in the host's PID namespace), with Falco's stock rules and ours
  in `agent/falco/rules.yaml`: a shell or download tool started by a container's own program, not by `docker exec` or
  a health check.
- Each match is sent to the agent as a log line; each rule's match counter is scraped as job `falco`.
- This server runs the same Falco through its Prometheus files, scraped by its own Prometheus.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `host-agent`: what runs in a host's containers reaches this server.

## Impact

- `agent/falco/` (the service and the rules), `agent/compose.yml`, `agent/config.yaml`,
  `infra/docker/prometheus/compose.yml` and `prometheus.yml`, README. No shared service changes.
- Each host: one more container, limited to 256 MB.
