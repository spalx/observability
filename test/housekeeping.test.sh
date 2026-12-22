#!/usr/bin/env bash
# Tests housekeeping.sh's setup against fake_opensearch.py, a stand-in for the OpenSearch and Dashboards calls it makes.
# Needs bash, curl and python3. pass and fail only print, so A && pass || fail is an if-then-else here.
# shellcheck disable=SC2015
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="${here}/../housekeeping.sh"
failed=0
server_pid=""

pass() { echo "ok   $*"; }
fail() {
  echo "FAIL $*"
  failed=1
}
stop_server() { [[ -n "$server_pid" ]] && kill "$server_pid" 2>/dev/null; wait "$server_pid" 2>/dev/null; server_pid=""; }
trap stop_server EXIT

# start_server <port> <request log> [<policy id>=<min_index_age> ...]
start_server() {
  : >"$2"
  python3 "${here}/fake_opensearch.py" "$@" &
  server_pid=$!
  for _ in $(seq 1 50); do curl -s "http://127.0.0.1:$1/" >/dev/null && return 0; sleep 0.1; done
  echo "The stand-in didn't start"
  exit 1
}

# run_setup <port> <groups>: loads the script without its loop and runs its setup once, for at most 20 seconds
run_setup() {
  local pid
  OPENSEARCH="http://127.0.0.1:$1" DASHBOARDS="http://127.0.0.1:$1" RETENTION_GROUPS="$2" \
    bash -c "source '${script}' && set_up" >/tmp/housekeeping-test.out 2>&1 &
  pid=$!
  for _ in $(seq 1 200); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid"
    echo "(still running after 20 seconds)" >>/tmp/housekeeping-test.out
  fi
  wait "$pid"
}

log=$(mktemp)

# A new group creates its policy
start_server 19201 "$log"
run_setup 19201 "alpha-logs=otel-logs-alpha-*=30d=10737418240"
code=$?
[[ "$code" -eq 0 ]] && pass "setup succeeds" || fail "setup exits ${code}: $(tail -3 /tmp/housekeeping-test.out)"
grep -q '^PUT /_plugins/_ism/policies/alpha-logs-retention .*"min_index_age":"30d"' "$log" \
  && pass "a new group creates its policy" || fail "no policy was created"
stop_server

# An unchanged group sends no update
start_server 19202 "$log" "alpha-logs-retention=30d"
run_setup 19202 "alpha-logs=otel-logs-alpha-*=30d=10737418240"
! grep -q '^PUT /_plugins/_ism/policies/' "$log" && pass "an unchanged group sends no update" \
  || fail "an unchanged group was updated"
! grep -q 'change_policy' "$log" && pass "an unchanged group moves no index" || fail "an unchanged group moved indices"
stop_server

# A changed age updates the policy with its sequence number and moves the existing indices
start_server 19203 "$log" "alpha-logs-retention=14d" "alpha-traces-retention=7d"
run_setup 19203 "alpha-logs=otel-logs-alpha-*=30d=10737418240
alpha-traces=alpha-jaeger-span-*,alpha-jaeger-service-*=7d=42949672960"
code=$?
[[ "$code" -eq 0 ]] && pass "setup succeeds after a change" || fail "setup exits ${code}: $(tail -3 /tmp/housekeeping-test.out)"
grep -q '^PUT /_plugins/_ism/policies/alpha-logs-retention?if_seq_no=7&if_primary_term=1 .*"min_index_age":"30d"' "$log" \
  && pass "a changed age updates the policy with its sequence number" || fail "the policy wasn't updated: $(grep PUT "$log")"
grep -q '^POST /_plugins/_ism/change_policy/otel-logs-alpha-\* .*"policy_id":"alpha-logs-retention"' "$log" \
  && pass "the indices already on it move to the new version" || fail "no change_policy for the existing indices"
! grep -q 'alpha-traces-retention?' "$log" && ! grep -q 'change_policy/alpha-jaeger' "$log" \
  && pass "an unchanged group beside it is left alone" || fail "the traces group was touched"
stop_server

# A move that failed after the policy changed is retried: the age matches, but an index is on an older version
INDEX_SEQ_NO=6 start_server 19204 "$log" "alpha-logs-retention=30d"
run_setup 19204 "alpha-logs=otel-logs-alpha-*=30d=10737418240"
! grep -q '^PUT /_plugins/_ism/policies/' "$log" && pass "a matching age sends no update" || fail "the policy was updated again"
grep -q '^POST /_plugins/_ism/change_policy/otel-logs-alpha-\* .*"policy_id":"alpha-logs-retention"' "$log" \
  && pass "indices left on an older version are moved" || fail "indices on an older version weren't moved"
stop_server

# A group with no index yet, such as the traces of a product that sends none, has nothing to move
NO_INDICES=1 start_server 19205 "$log" "alpha-traces-retention=7d"
run_setup 19205 "alpha-traces=alpha-jaeger-span-*,alpha-jaeger-service-*=7d=10737418240"
code=$?
[[ "$code" -eq 0 ]] && pass "a group with no index sets up" || fail "a group with no index: $(tail -3 /tmp/housekeeping-test.out)"
! grep -q 'change_policy' "$log" && pass "a group with no index moves none" || fail "a move was sent for no index"
stop_server

rm -f "$log" /tmp/housekeeping-test.out
exit "$failed"
