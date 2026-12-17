## 1. Exporter

- [x] 1.1 `agent/compose.yml`: node-exporter reads PID 1's network counters and the host's `/sys`, without
      container interfaces or connection tracking, on the same private network
- [x] 1.2 `infra/docker/prometheus/compose.yml`: the same for this server's node-exporter, over the vendored service

## 2. Docs and check

- [x] 2.1 The README says what the network metrics describe
- [x] 2.2 Test: with each stack running, the TCP and interface counters match the host's `/proc/1/net`, including a
      rise in retransmitted handshakes; the scrape works after a restart too; port 9100 isn't published; the other
      metrics keep their names
