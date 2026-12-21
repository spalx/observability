## 1. Flag

- [x] 1.1 `agent/compose.yml`: the textfile collector reads `/host/var/lib/node_exporter/textfile`. Verify with
  `docker compose config` that the agent's node-exporter has the flag
- [x] 1.2 `infra/docker/prometheus/compose.yml`: this server's node-exporter gets the shared command with the flag.
  Verify with `docker compose config` that the merged command keeps the shared flags and adds this one
- [x] 1.3 README: create the folder before the agent starts. Verify against a node-exporter without the folder that it
  reports `node_textfile_scrape_error 1`
