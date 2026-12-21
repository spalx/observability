## Context

Hosts run Ubuntu kernels with BTF. The agent receives Docker logs on the host's loopback and scrapes exporters on its
own network; this server runs its own Prometheus and Collector, which also takes Docker logs on the loopback.

## Decisions

**Falco's modern eBPF driver, in a container.** No kernel module or headers, nothing to rebuild on a kernel upgrade.
It runs privileged in the host's PID namespace, without which it can't read the processes already running at start.

**One definition, `agent/falco/compose.yml`, extended twice.** The agent adds its network, this server's overlay adds
Prometheus's. Extending the agent's whole compose file would require the agent's settings on this server.

**What Docker starts from outside doesn't count.** `docker exec` and health checks have their parent outside the
container: Falco's `container_entrypoint` macro (`runc`, `containerd-shim`, or `systemd` once re-parented) and
`proc.is_container_healthcheck`. Without both, health checks matched on a trial host.

**The stock rules stay loaded**, so their matches are logged too; only a product's alert decides which rules page.

## Risks / Trade-offs

- [Falco's load] → 2 to 6% of one CPU and about 50 MB on a 2 vCPU trial host, after a load peak of 380 to 550 MB as
  the kernel counts it, depending on the kernel build; limited to 1 GB.
- [A match a host's normal work makes] → Excluded in `agent/falco/rules.yaml` by container and command.
