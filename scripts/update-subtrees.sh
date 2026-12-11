#!/usr/bin/env bash
# Pulls every shared service from its standalone repository. Changes to them are made there, never here.
set -e
cd "$(git rev-parse --show-toplevel)"
source scripts/inc/services.sh

for service in "${SHARED_SERVICES[@]}"; do
  git subtree pull --prefix="services/shared/$service" "${SHARED_SERVICE_REPOS[$service]}" master --squash
done
