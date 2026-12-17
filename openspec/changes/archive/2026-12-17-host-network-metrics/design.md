## Context

node-exporter needs the host's network namespace for its network collectors, and nothing else from it. `pid: host` and
the `/:/host:ro` mount don't give it: `/proc/net` is a link to `self/net`, and `self` is the exporter. `/sys` shows
the interfaces of the namespace it was mounted in, which for the container's own `/sys` is the container's.

## Decisions

### The exporter reads PID 1's counters through a view of the host's `/proc`

`/proc/1/net` gives the host's counters to a reader in any network namespace. At start, the container fills a small
in-memory directory, `/procfs`, with links to the host's `/proc` entries, except that `self` and `net` lead to PID 1.
The exporter takes `/procfs` as its procfs and `/host/sys` as its sysfs. Two collectors ask the kernel over netlink by
default, which again answers for the exporter's own namespace, so both are told to read files instead.

Alternatives:

- **The host's network (`network_mode: host`)**, the usual advice. The exporter then listens in the host's namespace.
  A loopback address can't be reached by the Collector or Prometheus, which are on bridge networks; any other address
  has to be found per host, is open to every container on it, and depends on the host's firewall both to let the
  scrape in and to keep others out. Every one of these is a new way to lose the metrics or expose the port.
- **`--path.procfs=/host/proc/1`.** It lacks `/proc/stat`, `/proc/meminfo` and the rest, and the exporter doesn't start
  without `self`. It would take a second exporter, and still the same links.

### The server's change goes in this repository's overlay

The shared Prometheus service is vendored, and changed only in its own repository. `infra/docker/prometheus/` already
replaces parts of it for this server, and the exporter's command joins them.

## Risks

- An entry that appears in `/proc` after the exporter started, such as `/proc/mdstat` when a kernel module loads, is
  seen only after the exporter restarts. Network files aren't affected: `net` is one link.
- A host whose `/proc` hides other users' processes (`hidepid`) refuses the exporter PID 1. With `hidepid=1` the
  network and filesystem metrics are missing, and `node_scrape_collector_success` is 0 for them; with `hidepid=2` the
  exporter doesn't start, and the container never becomes healthy. Neither reports wrong numbers.
