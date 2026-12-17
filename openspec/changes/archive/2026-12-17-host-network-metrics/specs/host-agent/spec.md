## ADDED Requirements

### Requirement: A host's network metrics are the host's own
The network metrics the agent reports SHALL be those of the host's own network namespace, never of a container's: its
interfaces' traffic, its TCP, UDP and IP counters, its sockets and its neighbours. A network metric that can only be
read for a container SHALL NOT be reported. The interfaces that Docker makes for single containers SHALL be left out.
node-exporter SHALL be reachable only on the agent's private Docker network, and its port SHALL NOT be published on
the host.

#### Scenario: The host retransmits handshakes
- **WHEN** connections opened from the host get no answer, and `TCPSynRetrans` in the host's `/proc/1/net/netstat` rises
- **THEN** `node_netstat_TcpExt_TCPSynRetrans` for that host rises by the same amount

#### Scenario: The host's traffic
- **WHEN** the host's network card has received 60 GB since boot
- **THEN** `node_network_receive_bytes_total` for that card is 60 GB, and the Host dashboard's Network panel shows its
  rate

#### Scenario: From outside the agent's network
- **WHEN** someone requests port 9100 on any of the host's addresses
- **THEN** the connection is refused
