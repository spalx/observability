#!/usr/bin/env bash
# Writes each product's configuration into generated/ from PRODUCTS in env/.env: the Collector's routes, exporters and
# pipelines, one Jaeger per product with its own index prefix and UI port, the products' retention groups, and the
# Jaegers' scrape targets. run-all.sh and run-service.sh run it first; generated/ is never edited by hand.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
source scripts/inc/products.sh

read_products >/dev/null
mapfile -t PRODUCT_LIST < <(read_products)

# read_caps <setting> <array>: each product's cap in GiB, 10 unless the setting in env/.env names it, as <product>=<GiB>
# pairs separated by spaces or commas. Read before generated/ is replaced, so a bad pair leaves the last good
# configuration in place.
read_caps() {
  local setting="$1" pair product gib p
  local -n caps="$2"
  for p in "${PRODUCT_LIST[@]}"; do
    caps[$p]=10
  done
  for pair in $(sed -n "s/^${setting}=//p" env/.env | tail -n 1 | tr -d "\"'" | tr ',' ' '); do
    product="${pair%%=*}"
    gib="${pair#*=}"
    if [[ "$pair" != *=* || -z "$product" || -z "${caps[$product]+set}" ]]; then
      echo "Error: \"$pair\" in ${setting} doesn't name a product in PRODUCTS as <product>=<GiB>" >&2
      exit 1
    fi
    if [[ ! "$gib" =~ ^[1-9][0-9]{0,3}$ ]] || ((gib > 1000)); then
      echo "Error: \"$pair\" in ${setting} must give a whole number of GiB from 1 to 1000" >&2
      exit 1
    fi
    caps[$product]=$gib
  done
}
declare -A LOG_CAP_GIB=() TRACE_CAP_GIB=()
read_caps LOG_CAPS_GIB LOG_CAP_GIB
read_caps TRACE_CAPS_GIB TRACE_CAP_GIB

rm -rf generated
mkdir -p generated/otel-collector generated/jaeger generated/opensearch generated/prometheus/scrape.d

# The Collector: a route per product in each routing connector, and each product's exporters and pipelines. Each
# exporter queues at most 32 MiB while its store is slow, so a backed-up store refuses only its own product's data.
{
  echo "# Written by scripts/generate.sh from PRODUCTS in env/.env; merged over the shared config and central.yaml."
  echo "connectors:"
  echo "  # A product with no route here (none can push without a token) is dropped."
  echo "  routing/logs:"
  echo "    error_mode: ignore"
  echo "    table:"
  for p in "${PRODUCT_LIST[@]}" observability; do
    echo "      - context: resource"
    echo "        condition: attributes[\"product\"] == \"$p\""
    echo "        pipelines: [logs/$p]"
  done
  echo "  routing/traces:"
  echo "    error_mode: ignore"
  echo "    table:"
  for p in "${PRODUCT_LIST[@]}"; do
    echo "      - context: resource"
    echo "        condition: attributes[\"product\"] == \"$p\""
    echo "        pipelines: [traces/$p]"
  done
  echo "exporters:"
  for p in "${PRODUCT_LIST[@]}"; do
    cat <<YAML
  opensearch/$p:
    http:
      endpoint: http://opensearch:9200
    logs_index: otel-logs-$p
    logs_index_time_format: "yyyy.MM.dd"
    retry_on_failure:
      enabled: true
      max_elapsed_time: 60s
    sending_queue:
      enabled: true
      sizer: bytes
      queue_size: 33554432
  otlphttp/jaeger-$p:
    endpoint: http://jaeger-$p:4318
    tls:
      insecure: true
    retry_on_failure:
      enabled: true
      max_elapsed_time: 60s
    sending_queue:
      enabled: true
      sizer: bytes
      queue_size: 33554432
YAML
  done
  echo "service:"
  echo "  pipelines:"
  for p in "${PRODUCT_LIST[@]}"; do
    cat <<YAML
    logs/$p:
      receivers: [routing/logs]
      exporters: [opensearch/$p]
    traces/$p:
      receivers: [routing/traces]
      exporters: [otlphttp/jaeger-$p]
YAML
  done
} > generated/otel-collector/products.yaml

# The Collector's masking of this server's own: OTEL_MASK_EXTRA_KEYS from env/.env, appended to the shared key lists,
# and env/otel-collector/masking.yaml, merged over the shared config as its stack.yaml. Without them, only the shared
# rules apply.
mask_keys="$(sed -n 's/^OTEL_MASK_EXTRA_KEYS=//p' env/.env | tail -n 1)"
mask_keys="${mask_keys#[\"\']}"
mask_keys="${mask_keys%[\"\']}"
if [[ -n "$mask_keys" && ! "$mask_keys" =~ ^\|[^\\\$\'\"]+$ ]]; then
  echo "Error: OTEL_MASK_EXTRA_KEYS in env/.env must be alternatives each starting with \"|\", with no backslash, \"\$\" or quote" >&2
  exit 1
fi
{
  echo "# Written by scripts/generate.sh from env/.env and env/otel-collector/masking.yaml."
  echo "services:"
  echo "  otel-collector:"
  echo "    environment:"
  echo "      OTEL_MASK_EXTRA_KEYS: '$mask_keys'"
  if [[ -f env/otel-collector/masking.yaml ]]; then
    echo "    volumes:"
    echo "      - ../../../env/otel-collector/masking.yaml:/etc/otelcol-contrib/stack.yaml:ro"
  fi
} > generated/otel-collector/compose.yml

# One Jaeger per product, extending the vendored one, its UI on the host's loopback at 16686, 16687, ...
{
  echo "# Written by scripts/generate.sh from PRODUCTS in env/.env."
  echo "services:"
  port=16686
  for p in "${PRODUCT_LIST[@]}"; do
    cat <<YAML
  jaeger-$p:
    extends:
      file: compose.yml
      service: jaeger
    command: ["--config", "/etc/jaeger/config.yaml", "--config", "/etc/jaeger/product.yaml"]
    volumes:
      - ../../../generated/jaeger/$p.yaml:/etc/jaeger/product.yaml:ro
    ports: !override
      - 127.0.0.1:$port:16686
    networks:
      - observability-network
YAML
    printf 'extensions:\n  jaeger_storage:\n    backends:\n      opensearch:\n        opensearch:\n          indices:\n            index_prefix: %s\n' \
      "$p" > "generated/jaeger/$p.yaml"
    port=$((port + 1))
  done
  echo "networks:"
  echo "  observability-network:"
  echo "    external: true"
} > generated/jaeger/compose.yml

# Retention: logs 30 days or the product's log cap and traces 7 days or its trace cap, so one product filling its cap
# deletes only its own oldest indices; this server's own logs 30 days or 10 GiB.
{
  echo "# Written by scripts/generate.sh from PRODUCTS, LOG_CAPS_GIB and TRACE_CAPS_GIB in env/.env."
  echo "services:"
  echo "  housekeeping:"
  echo "    environment:"
  echo "      RETENTION_GROUPS: |"
  for p in "${PRODUCT_LIST[@]}"; do
    echo "        $p-logs=otel-logs-$p-*=30d=$((LOG_CAP_GIB[$p] * 1073741824))"
    echo "        $p-traces=$p-jaeger-span-*,$p-jaeger-service-*=7d=$((TRACE_CAP_GIB[$p] * 1073741824))"
  done
  echo "        observability-logs=otel-logs-observability-*=30d=10737418240"
} > generated/opensearch/compose.yml

# Each product's Jaeger, for the telemetry pipeline's health.
{
  echo "# Written by scripts/generate.sh from PRODUCTS in env/.env."
  echo "scrape_configs:"
  echo "  - job_name: jaeger"
  echo "    static_configs:"
  for p in "${PRODUCT_LIST[@]}"; do
    echo "      - targets: [\"jaeger-$p:8888\"]"
    echo "        labels: {product: observability, jaeger: $p}"
  done
} > generated/prometheus/scrape.d/jaeger.yml

echo "Generated the configuration for: ${PRODUCT_LIST[*]}"
