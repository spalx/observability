#!/usr/bin/env bash
# Starts one service: scripts/run-service.sh <service> [prod|dev]
set -e
cd "$(git rev-parse --show-toplevel)"

SERVICE="$1"
ENVIRONMENT="${2:-prod}"
source scripts/inc/services.sh
source scripts/inc/products.sh
source scripts/inc/service-utils.sh

if [[ ! " ${SHARED_SERVICES[*]} ${CORE_SERVICES[*]} " =~ " ${SERVICE} " ]]; then
  echo "Usage: scripts/run-service.sh <${SHARED_SERVICES[*]} ${CORE_SERVICES[*]}> [prod|dev]" >&2
  exit 1
fi

check_run_env "$ENVIRONMENT" "$SERVICE"
scripts/generate.sh
prepare_env "$SERVICE"
run_service "$SERVICE" "$ENVIRONMENT"
