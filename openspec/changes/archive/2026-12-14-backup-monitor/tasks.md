## 1. Exporter

- [x] 1.1 Test first: grouping objects by folder (newest time and size, the previous size), ignore patterns, allowed
      ages by pattern with the 13-hour default, and product from the first segment or the mapping
- [x] 1.2 `services/core/backup-monitor/`: the scanner over a paginated listing, a timer and an HTTP metrics endpoint
      serving the last scan; a failed bucket reports `backup_scan_success 0` and keeps its last folders; a test starts
      the module itself and reads its metrics
- [x] 1.3 Image (pinned Python, dependencies locked from `requirements.in`, non-root), `compose.yml` with a health
      check and the Collector logging the other services use, `config.yaml.example` and `.env.example`, and
      `pyproject.toml` for pytest and ruff

## 2. Server

- [x] 2.1 The service in `scripts/inc/services.sh`, and a run refuses to start without `env/backup-monitor/config.yaml`;
      the config and `.env` are ignored, their examples tracked
- [x] 2.2 Prometheus scrapes the monitor with `honor_labels: true`; Prometheus and the monitor share a network
- [x] 2.3 Test first: promtool tests for `BackupOverdue`, `BackupShrank`, `BackupScanFailing` and `BackupMonitorDown`,
      then the rules in `infra/docker/prometheus/rules/`

## 3. CI and docs

- [x] 3.1 CI runs the exporter's tests, builds its image and runs promtool tests on this server's own rules
- [x] 3.2 README: what the monitor watches, its configuration, and a list-only key
- [x] 3.3 End to end: with moto's S3 server standing in for object storage (MinIO no longer publishes an image), a
      new folder is reported, a stale one and a shrunken one alert, a bad credential alerts, and an ignored folder is
      not reported
