#!/usr/bin/env bash
# Applies a retention policy per group of indices and the Dashboards index pattern, and keeps each group under its
# size cap. RETENTION_GROUPS holds one group per line: <name>=<comma-separated index patterns>=<max age>=<max bytes>.
# With OTEL_EXPORTER_OTLP_METRICS_ENDPOINT set, each successful pass is reported there as a gauge over OTLP/HTTP.
set -uo pipefail

OPENSEARCH="${OPENSEARCH:-http://opensearch:9200}"
DASHBOARDS="${DASHBOARDS:-http://dashboards:5601}"
OK_FILE=/tmp/housekeeping-ok

mapfile -t GROUPS_LIST < <(grep -v '^[[:space:]]*$' <<<"${RETENTION_GROUPS:?}")

put() {
  curl -sf -X PUT -H 'Content-Type: application/json' "$1" -d "$2" >/dev/null
}

# Deletes each matching index once it is older than the group's age; attached to new indices by ism_template. When the
# policy exists with another age, it is updated, guarded by the sequence number read.
apply_policy() {
  local name=$1 patterns=$2 age=$3 policy_id="$1-retention" json_patterns body existing current seq_no primary_term
  json_patterns=$(awk -v RS=',' 'NF {printf "%s\"%s\"", sep, $1; sep=","}' <<<"$patterns")
  body="{\"policy\":{\"description\":\"Delete ${name} indices ${age} after creation\",\"default_state\":\"hot\",
      \"states\":[{\"name\":\"hot\",\"actions\":[],\"transitions\":[{\"state_name\":\"delete\",\"conditions\":{\"min_index_age\":\"${age}\"}}]},
        {\"name\":\"delete\",\"actions\":[{\"delete\":{}}],\"transitions\":[]}],
      \"ism_template\":[{\"index_patterns\":[${json_patterns}],\"priority\":100}]}}"
  if ! existing=$(curl -sf "${OPENSEARCH}/_plugins/_ism/policies/${policy_id}"); then
    put "${OPENSEARCH}/_plugins/_ism/policies/${policy_id}" "$body"
    return
  fi
  current=$(grep -o '"min_index_age":"[^"]*"' <<<"$existing" | head -1 | cut -d'"' -f4)
  seq_no=$(grep -o '"_seq_no":[0-9]*' <<<"$existing" | cut -d: -f2)
  if [[ "$current" != "$age" ]]; then
    primary_term=$(grep -o '"_primary_term":[0-9]*' <<<"$existing" | cut -d: -f2)
    existing=$(curl -sf -X PUT -H 'Content-Type: application/json' \
      "${OPENSEARCH}/_plugins/_ism/policies/${policy_id}?if_seq_no=${seq_no}&if_primary_term=${primary_term}" -d "$body") \
      || return 1
    seq_no=$(grep -o '"_seq_no":[0-9]*' <<<"$existing" | cut -d: -f2)
    echo "The ${name} retention changed from ${current} to ${age}"
  fi
  move_to_latest "$policy_id" "$patterns" "$seq_no"
}

# Indices keep the policy version they were given, so any on an older one than seq_no are moved to the latest. Checked
# at every setup, a move that failed after the policy changed is retried.
move_to_latest() {
  local policy_id=$1 patterns=$2 seq_no=$3 indices explained older
  # Explain refuses patterns that match no index, such as the traces of a product that sends none.
  indices=$(curl -sf "${OPENSEARCH}/_cat/indices/${patterns}?h=index") || return 1
  [[ -z "$indices" ]] && return 0
  explained=$(curl -sf "${OPENSEARCH}/_plugins/_ism/explain/${patterns}") || return 1
  older=$(grep -o '"policy_seq_no":[0-9]*' <<<"$explained" | cut -d: -f2 | grep -vx "$seq_no" || true)
  [[ -z "$older" ]] && return 0
  curl -sf -X POST -H 'Content-Type: application/json' "${OPENSEARCH}/_plugins/_ism/change_policy/${patterns}" \
    -d "{\"policy_id\":\"${policy_id}\"}" >/dev/null
}

# Tries every step, so one refused step doesn't hold up the others. Past the flood stage, the index pattern and any
# new policy are refused, because the indices that store them are read-only.
set_up() {
  local group name patterns age _ failed=0
  for group in "${GROUPS_LIST[@]}"; do
    IFS='=' read -r name patterns age _ <<<"$group"
    apply_policy "$name" "$patterns" "$age" || { failed=1; echo "Couldn't set up the ${name} retention policy"; }
  done
  # A single node has nowhere to put a replica.
  put "${OPENSEARCH}/_index_template/otel-logs" \
    '{"index_patterns":["otel-logs-*"],"template":{"settings":{"number_of_replicas":0}}}' \
    || { failed=1; echo "Couldn't set up the otel-logs index template"; }
  curl -sf -X POST -H 'Content-Type: application/json' -H 'osd-xsrf: true' \
    "${DASHBOARDS}/api/saved_objects/index-pattern/otel-logs?overwrite=true" \
    -d '{"attributes":{"title":"otel-logs-*","timeFieldName":"@timestamp"}}' >/dev/null \
    || { failed=1; echo "Couldn't set up the Dashboards index pattern"; }
  return "$failed"
}

# Deletes a group's oldest indices, by creation time, while they together exceed its cap, but never its newest.
enforce_cap() {
  local name=$1 patterns=$2 max_bytes=$3 rows count total oldest
  while :; do
    rows=$(curl -sf "${OPENSEARCH}/_cat/indices/${patterns}?h=index,creation.date,store.size&bytes=b&s=creation.date") \
      || return 1
    count=$(grep -c . <<<"$rows")
    total=$(awk '{s += $3} END {print s + 0}' <<<"$rows")
    (( count > 1 && total > max_bytes )) || return 0
    oldest=$(awk 'NR == 1 {print $1}' <<<"$rows")
    curl -sf -X DELETE "${OPENSEARCH}/${oldest}" >/dev/null || return 1
    echo "Deleted ${oldest}: the ${name} indices held ${total} bytes, more than ${max_bytes}"
  done
}

# One node can't place a replica, so an index asking for one keeps the cluster yellow. Past the flood stage indices
# refuse this, so it is retried every pass and never holds up the size checks.
keep_single_node_green() {
  put "${OPENSEARCH}/_cluster/settings" \
    '{"persistent":{"cluster.default_number_of_replicas":0,"plugins.index_state_management.history.number_of_replicas":0}}' \
    && put "${OPENSEARCH}/_all/_settings?expand_wildcards=all" '{"index":{"number_of_replicas":0}}'
}

# Sends the time of a successful pass as the gauge opensearch_housekeeping_last_success_timestamp_seconds. A failed
# send is logged and never fails the pass.
report_success() {
  local endpoint=${OTEL_EXPORTER_OTLP_METRICS_ENDPOINT:-} now
  [[ -n "$endpoint" ]] || return 0
  now=$(date +%s)
  curl -sf -m 10 -X POST -H 'Content-Type: application/json' "$endpoint" -d "{\"resourceMetrics\":[{
    \"resource\":{\"attributes\":[{\"key\":\"service.name\",\"value\":{\"stringValue\":\"opensearch-housekeeping\"}}]},
    \"scopeMetrics\":[{\"metrics\":[{\"name\":\"opensearch_housekeeping_last_success_timestamp_seconds\",
      \"description\":\"Unix time of the latest housekeeping pass that succeeded\",
      \"gauge\":{\"dataPoints\":[{\"timeUnixNano\":\"${now}000000000\",\"asDouble\":${now}}]}}]}]}]}" >/dev/null \
    || echo "Couldn't report the successful pass to ${endpoint}"
}

# Setup never holds up the size checks, which only delete indices and so still work past the flood stage. Until setup
# succeeds, it is retried and passes run every minute; after that, hourly. A pass succeeds when its size checks do.
main() {
  local set_up_done=0 ok group name patterns max_bytes
  while :; do
    if (( ! set_up_done )); then
      if set_up; then
        set_up_done=1
        echo "Retention policies and the Dashboards index pattern are set up"
      else
        echo "The retention setup is incomplete; retrying in a minute"
      fi
    fi
    keep_single_node_green || echo "Couldn't set every index to 0 replicas; retrying at the next pass"
    ok=1
    for group in "${GROUPS_LIST[@]}"; do
      IFS='=' read -r name patterns _ max_bytes <<<"$group"
      enforce_cap "$name" "$patterns" "$max_bytes" \
        || { ok=0; echo "The ${name} size check failed; retrying at the next pass"; }
    done
    if (( ok )); then
      touch "$OK_FILE"
      report_success
    fi
    if (( set_up_done )); then sleep 3600; else sleep 60; fi
  done
}

# Loaded by a test, only its functions are defined.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main
fi
