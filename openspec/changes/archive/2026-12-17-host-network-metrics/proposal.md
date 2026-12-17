## Why

Every host's network metrics describe the node-exporter container, not the host. The exporter runs on a Docker bridge
network, and the kernel answers `/proc/net` and `/sys/class/net` for the network namespace of whoever reads them. So
a host that has sent millions of TCP segments shows a few thousand, its retransmitted handshakes show as zero, and
the Host dashboard's Network panel shows the traffic of the scrape itself. An alert on any of these could never fire.

## What Changes

- node-exporter reads the network counters of the host's first process, in the agent and on this server, so TCP
  counters, interface counters, sockets and neighbours are the host's.
- It stays on its private Docker network. The scrape target doesn't change and no port opens on the host.
- The ends of containers' interfaces (`veth…`) are left out: each container start makes a new one, and cAdvisor
  already reports each container's traffic.
- Connection-tracking metrics (`node_nf_conntrack_*`) are no longer reported. The kernel gives the exporter only its
  own container's, whichever path it reads, and no rule or dashboard uses them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `host-agent`: a host's network metrics are the host's own.
- `telemetry-storage`: the server's own network metrics are too.

## Impact

`agent/compose.yml`, `infra/docker/prometheus/compose.yml` and the README. The series keep their names and labels. On
the first scrape after the update the counters jump from the container's values to the host's, so the Network panel
shows one spike for up to 5 minutes. CPU, memory and disk metrics are unchanged.
