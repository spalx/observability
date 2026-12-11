## 1. Agent

- [x] 1.1 `agent/compose.override.yml.example` and `agent/extra.yaml.example`, both ignored once copied; the README
      explains them
- [x] 1.2 Test: with an override joining a second network and an extra scrape job, the job's metrics reach a server;
      without the files, the agent starts as before

## 2. Server

- [x] 2.1 Prometheus mounts `env/prometheus/rules.d/` and loads its files; Perses mounts `env/perses/provisioning.d/`.
      Both folders are tracked empty, their files ignored
- [x] 2.2 Test: a rule file and a dashboard dropped in are loaded; empty folders change nothing. CI passes
