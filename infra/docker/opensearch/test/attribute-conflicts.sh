#!/usr/bin/env bash
# Indexes log lines whose attributes conflict in type into a fresh otel-logs-* index, and checks every line is stored
# and searchable by an attribute's dotted path. Usage: attribute-conflicts.sh <OpenSearch URL>
set -uo pipefail
OS="${1:?usage: attribute-conflicts.sh <OpenSearch URL>}"
INDEX="otel-logs-conflicttest-$(date +%s)"
failed=0

index_line() {
  local code
  code=$(curl -s -o /tmp/conflict-response -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
    "$OS/$INDEX/_doc?refresh=true" -d "$1")
  if [[ "$code" != 201 ]]; then
    echo "refused ($code): $1"
    failed=1
  fi
}

index_line '{"body":"first","attributes":{"candidate":3,"attr":{"config":"plain text"}}}'
index_line '{"body":"second","attributes":{"candidate":"anthropic:claude-sonnet-5-5:medium","attr":{"config":{"_id":"x"}}}}'

found=$(curl -s -H 'Content-Type: application/json' "$OS/$INDEX/_search" \
  -d '{"query":{"term":{"attributes.candidate":"anthropic:claude-sonnet-5-5:medium"}}}' \
  | python3 -c 'import json,sys; print(json.load(sys.stdin).get("hits",{}).get("total",{}).get("value",0))')
if [[ "$found" != 1 ]]; then
  echo "a search by attributes.candidate found $found lines, not 1"
  failed=1
fi

curl -s -X DELETE "$OS/$INDEX" >/dev/null
if (( failed )); then echo "FAIL"; exit 1; fi
echo "PASS: both lines stored, and found by attributes.candidate"
