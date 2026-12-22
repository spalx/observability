#!/usr/bin/env bash
# Runs generate.sh in a copy of this checkout and checks the retention groups it writes, and what it refuses.
# Needs git and bash 4 or later.
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp -R "$root/scripts" "$root/env" "$work/"
git -C "$work" init -q
failed=0

# generate <PRODUCTS> <TRACE_CAPS_GIB> <LOG_CAPS_GIB>
generate() {
  printf 'PRODUCTS="%s"\nTRACE_CAPS_GIB="%s"\nLOG_CAPS_GIB="%s"\n' "$1" "$2" "$3" >"$work/env/.env"
  output=$(cd "$work" && scripts/generate.sh 2>&1)
}
group() { sed -n "s/^ *\($1=.*\)$/\1/p" "$work/generated/opensearch/compose.yml"; }
expect() {
  if [[ "$2" == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: wanted '$3', got '$2'"; failed=1; fi
}
refuses() {
  local before
  before=$(cat "$work/generated/opensearch/compose.yml")
  generate "alpha beta" "" "$2"
  if [[ "$output" == *"$3"*LOG_CAPS_GIB* && "$(cat "$work/generated/opensearch/compose.yml")" == "$before" ]]; then
    echo "ok   $1"
  else
    echo "FAIL $1: $output"
    failed=1
  fi
}
gib=$((1024 ** 3))

generate "alpha beta" "" ""
expect "logs are kept 30 days or 10 GiB" "$(group alpha-logs)" "alpha-logs=otel-logs-alpha-*=30d=$((10 * gib))"
expect "traces are kept 7 days or 10 GiB" "$(group beta-traces)" \
  "beta-traces=beta-jaeger-span-*,beta-jaeger-service-*=7d=$((10 * gib))"
expect "the server's own logs are kept 30 days or 10 GiB" "$(group observability-logs)" \
  "observability-logs=otel-logs-observability-*=30d=$((10 * gib))"

generate "alpha beta" "beta=20" "alpha=35"
expect "a product's own log cap" "$(group alpha-logs)" "alpha-logs=otel-logs-alpha-*=30d=$((35 * gib))"
expect "it leaves its traces' cap alone" "$(group alpha-traces)" \
  "alpha-traces=alpha-jaeger-span-*,alpha-jaeger-service-*=7d=$((10 * gib))"
expect "a product's own trace cap" "$(group beta-traces)" \
  "beta-traces=beta-jaeger-span-*,beta-jaeger-service-*=7d=$((20 * gib))"
expect "it leaves its logs' cap alone" "$(group beta-logs)" "beta-logs=otel-logs-beta-*=30d=$((10 * gib))"

refuses "a cap for an unknown product changes nothing" "gamma=20" '"gamma=20"'
refuses "a cap that isn't a whole number changes nothing" "alpha=1.5" '"alpha=1.5"'
refuses "a cap over 1000 changes nothing" "alpha=2000" '"alpha=2000"'
exit "$failed"
