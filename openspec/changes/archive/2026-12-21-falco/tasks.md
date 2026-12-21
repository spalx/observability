## 1. Falco

- [x] 1.1 `agent/falco/compose.yml` and `agent/falco/rules.yaml`, extended by the agent with its network. Verify with
  `docker compose config` that the agent's Falco is privileged, in the host's PID namespace, on the agent's network
- [x] 1.2 This server's overlay extends the same file on Prometheus's network; `prometheus.yml` scrapes it. Verify with
  `docker compose config`
- [x] 1.3 Scrape job `falco` in `agent/config.yaml`; README section. Verify on a trial host that a Node process
  starting a shell matches, a copied program run matches the stock rule, and `docker exec` and health checks don't
