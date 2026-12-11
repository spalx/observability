#!/usr/bin/env bash
# Starts the whole server: scripts/run-all.sh [prod|dev]
set -e
cd "$(git rev-parse --show-toplevel)"

ENVIRONMENT="${1:-prod}"
source scripts/inc/services.sh
source scripts/inc/products.sh
source scripts/inc/service-utils.sh

SERVICES=("${SHARED_SERVICES[@]}" "${CORE_SERVICES[@]}")
check_run_env "$ENVIRONMENT" "${SERVICES[@]}"
scripts/generate.sh
prepare_env "${SERVICES[@]}"

for service in "${SERVICES[@]}"; do
  run_service "$service" "$ENVIRONMENT"
done
