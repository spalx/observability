#!/usr/bin/env bash
# Issues the endpoint's first Let's Encrypt certificate: scripts/issue-certificate.sh <host>
# Run it once, before the reverse proxy is started, since it answers the challenge on port 80 itself. The certbot
# service renews it from then on. It registers without an email address and accepts Let's Encrypt's terms.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

HOST="${1:?usage: scripts/issue-certificate.sh <host>}"

docker volume create observability-letsencrypt >/dev/null
docker run --rm -p 80:80 -v observability-letsencrypt:/etc/letsencrypt certbot/certbot:v5.11.0 \
  certonly --standalone --non-interactive --agree-tos --register-unsafely-without-email \
  --cert-name telemetry -d "$HOST"
