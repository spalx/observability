## 1. Counting

- [x] 1.1 Test first: `infra/docker/otel-collector/test/probe-answers.test.sh` runs the pinned Collector over sample
  access records. Verify it fails before the pipeline exists
  Done 2026-12-22: failed without it; 8 of 8 with it
- [x] 1.2 `probe-answers.yaml`, fed by `central.yaml`'s log pipelines and loaded by `compose.yml`. Verify the full
  config set end to end
  Done 2026-12-22: access records pushed through the full config set into a real Prometheus gave the metric with these
  labels, and a single request gave a single sample
- [x] 1.3 README. Search for product names
