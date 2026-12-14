#!/usr/bin/env bash

service_path() {
  local service="$1"
  if [[ " ${CORE_SERVICES[*]} " =~ " ${service} " ]]; then
    echo "services/core/${service}"
  else
    echo "services/shared/${service}"
  fi
}

# A setting's value in an env file, quotes removed; empty when the file or the setting is missing.
env_value() {
  local file="$1" key="$2"
  [[ -f "$file" ]] || return 0
  sed -n "s/^${key}=//p" "$file" | tail -n 1 | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/"
}

# Every service whose directory has a .env.example needs its env/<service>/.env.
check_env_files() {
  local failed=0 service path
  for service in "$@"; do
    path="$(service_path "$service")"
    if [[ -f "$path/.env.example" && ! -f "env/$service/.env" ]]; then
      echo "Error: env/$service/.env is missing; copy it from env/$service/.env.example" >&2
      failed=1
    fi
  done
  return "$failed"
}

# Every untracked file a service mounts must exist, copied from its example.
check_required_files() {
  local failed=0 entry service file
  for entry in "${REQUIRED_FILES[@]}"; do
    IFS=: read -r service file <<<"$entry"
    [[ " $* " =~ " ${service} " ]] || continue
    if [[ ! -f "$file" ]]; then
      echo "Error: $file is missing; copy it from $file.example" >&2
      failed=1
    fi
  done
  return "$failed"
}

# A set data directory must be an absolute path to an existing directory owned by the container's user, so a volume
# that isn't mounted never lets Docker create the directory on the system disk. Empty means a Docker named volume.
check_data_dirs() {
  local failed=0 entry service key owner dir
  for entry in "${DATA_DIRS[@]}"; do
    IFS=: read -r service key owner <<<"$entry"
    [[ " $* " =~ " ${service} " ]] || continue
    dir="$(env_value "env/$service/.env" "$key")"
    [[ -n "$dir" ]] || continue
    if [[ "$dir" != /* ]]; then
      echo "Error: $key in env/$service/.env must be an absolute path: $dir" >&2
      failed=1
    elif [[ ! -d "$dir" ]]; then
      echo "Error: $key in env/$service/.env names a missing directory: $dir" >&2
      failed=1
    elif [[ "$(stat -c %u "$dir" 2>/dev/null || stat -f %u "$dir")" != "$owner" ]]; then
      echo "Error: $key in env/$service/.env names $dir, which must be owned by uid $owner" >&2
      failed=1
    fi
  done
  return "$failed"
}

# The token map must hold exactly one token for each product in PRODUCTS; in production none may be the example's, and
# no two products may share one.
check_tokens() {
  local env="$1" file="env/reverse-proxy/tokens.conf" failed=0 product mapped duplicates
  if [[ ! -f "$file" ]]; then
    echo "Error: $file is missing; copy it from $file.example" >&2
    return 1
  fi
  mapped="$(sed -nE 's/^[[:space:]]*"Bearer [^"]+"[[:space:]]+([a-z0-9-]+);.*/\1/p' "$file" | sort)"
  while IFS= read -r product; do
    if ! grep -qx "$product" <<<"$mapped"; then
      echo "Error: $file has no token for $product, which PRODUCTS in env/.env names" >&2
      failed=1
    fi
  done < <(read_products)
  while IFS= read -r product; do
    if ! read_products | grep -qx "$product"; then
      echo "Error: $file has a token for $product, which PRODUCTS in env/.env doesn't name" >&2
      failed=1
    fi
  done <<<"$mapped"
  if [[ "$env" == "prod" ]] && grep -q 'replace-with-' "$file"; then
    echo "Error: $file still holds an example token" >&2
    failed=1
  fi
  duplicates="$(grep -oE '"Bearer [^"]+"' "$file" | sort | uniq -d)"
  if [[ -n "$duplicates" ]]; then
    echo "Error: $file gives two products the same token" >&2
    failed=1
  fi
  return "$failed"
}

# The endpoint's certificate, in the volume the proxy and certbot share. Prod needs the one
# scripts/issue-certificate.sh issued; dev gets a self-signed one in its place, so the proxy starts.
check_certs() {
  local env="$1" volume=observability-letsencrypt live=/le/live/telemetry
  if docker run --rm -v "$volume:/le" nginx:1.31.10 test -f "$live/fullchain.pem" 2>/dev/null; then
    return 0
  fi
  if [[ "$env" == "prod" ]]; then
    echo "Error: no certificate for the endpoint yet; issue it with scripts/issue-certificate.sh <host>" >&2
    return 1
  fi
  local tmp
  tmp="$(mktemp -d)"
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=localhost" \
    -keyout "$tmp/privkey.pem" -out "$tmp/fullchain.pem" >/dev/null 2>&1
  docker volume create "$volume" >/dev/null
  docker run --rm -v "$volume:/le" -v "$tmp:/src:ro" nginx:1.31.10 \
    sh -c "mkdir -p $live && cp /src/fullchain.pem /src/privkey.pem $live/"
  rm -rf "$tmp"
}

# Every check runs before anything is copied, built or started, so a bad env file changes nothing.
check_run_env() {
  local env="$1"
  shift
  local failed=0
  read_products >/dev/null || return 1
  check_env_files "$@" || failed=1
  check_required_files "$@" || failed=1
  if [[ "$env" == "prod" ]]; then
    check_data_dirs "$@" || failed=1
  fi
  if [[ " $* " =~ " reverse-proxy " ]]; then
    check_tokens "$env" || failed=1
    check_certs "$env" || failed=1
  fi
  return "$failed"
}

prepare_env() {
  local network service path
  for network in "${NETWORKS[@]}"; do
    docker network inspect "$network" >/dev/null 2>&1 || docker network create "$network" >/dev/null
  done
  # Compose reads each service's .env from its own directory.
  for service in "$@"; do
    path="$(service_path "$service")"
    if [[ -f "env/$service/.env" ]]; then
      cp "env/$service/.env" "$path/.env"
    fi
  done
}

compose_files() {
  local service="$1" env="$2" path
  path="$(service_path "$service")"
  local files="-f $path/compose.yml"
  if [[ "$env" == "dev" && -f "$path/compose.dev.yml" ]]; then
    files="$files -f $path/compose.dev.yml"
  fi
  if [[ -f "infra/docker/$service/compose.yml" ]]; then
    files="$files -f infra/docker/$service/compose.yml"
  fi
  # Written by scripts/generate.sh from PRODUCTS.
  if [[ -f "generated/$service/compose.yml" ]]; then
    files="$files -f generated/$service/compose.yml"
  fi
  echo "$files"
}

run_service() {
  local service="$1" env="$2" files
  files="$(compose_files "$service" "$env")"
  echo "Starting service: $service"
  # shellcheck disable=SC2086
  docker compose $files build
  # shellcheck disable=SC2086
  if ! docker compose $files up -d --remove-orphans --wait; then
    echo "Error: $service did not become healthy" >&2
    # shellcheck disable=SC2086
    docker compose $files ps -a >&2
    return 1
  fi
}
