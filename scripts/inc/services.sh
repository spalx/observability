#!/usr/bin/env bash

# Shared services, vendored as git subtrees from their standalone repositories and changed only there. Started in this order, before the core services.
SHARED_SERVICES=(
  prometheus
  perses
  opensearch
  jaeger
  otel-collector
)

declare -A SHARED_SERVICE_REPOS
SHARED_SERVICE_REPOS=(
  [prometheus]="git@github.com:spalx/prometheus.git"
  [perses]="git@github.com:spalx/perses.git"
  [opensearch]="git@github.com:spalx/opensearch.git"
  [jaeger]="git@github.com:spalx/jaeger.git"
  [otel-collector]="git@github.com:spalx/otel-collector.git"
)

# This repo's own services, started after the shared ones.
CORE_SERVICES=(
  reverse-proxy
  backup-monitor
)

# Untracked files a service mounts, which a run checks before starting anything: service:path. Without one, Docker
# would mount an empty directory in its place.
REQUIRED_FILES=(
  backup-monitor:env/backup-monitor/config.yaml
)

# Data directories a production run checks before starting anything: service:setting:owner uid.
DATA_DIRS=(
  prometheus:PROMETHEUS_DATA_DIR:65534
  prometheus:ALERTMANAGER_DATA_DIR:65534
  opensearch:OPENSEARCH_DATA_DIR:1000
)

# The networks the overlays join: the stores share observability-network with the Collector and Perses; the reverse
# proxy shares edge-network with the Collector only.
NETWORKS=(
  observability-network
  edge-network
)
