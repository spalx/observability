#!/usr/bin/env bash
# Runs the pinned Collector with probe-answers.yaml over sample access records and checks what it counts.
# Needs Docker and python3.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
config="${here}/../probe-answers.yaml"
# Docker would mount a missing file as an empty directory.
[[ -f "$config" ]] || { echo "FAIL infra/docker/otel-collector/probe-answers.yaml doesn't exist"; exit 1; }
image=$(awk '$1 == "FROM" && $2 ~ /^otel\/opentelemetry-collector-contrib:/ { print $2 }' "${here}/../../../../services/shared/otel-collector/Dockerfile")
work=$(mktemp -d)
container="probe-answers-test-$$"
trap 'docker rm -f "$container" >/dev/null 2>&1; rm -rf "$work"' EXIT
mkdir "$work/in" "$work/out"
chmod 755 "$work" "$work/in"
chmod 777 "$work/out"

# record <path> <status> <bytes> [method] [further JSON fields]
record() {
  printf '{"time":"2026-01-01T00:00:00+00:00","host":"site.example","method":"%s","path":"%s","status":"%s","bytes":%s,"ip":"192.0.2.1"%s}\n' \
    "${4:-GET}" "$1" "$2" "$3" "${5:-}"
}
{
  # The site's fallback page, and scans answered with it
  record /@vite/client 200 397
  record /.env 200 397
  record /.env.production 200 397
  # The same for an admin panel, whose fallback page differs from the site's
  record /admin/@vite/client 200 1070
  record /admin/.env 200 1070
  # Real answers, one of each kind
  record /api/.env 200 1204
  record /.git/config 206 100
  record /@fs/etc/passwd 200 2001
  record /@id/__vite-browser-external:x 200 2002
  record /__vite-browser-external 200 2003
  # Never counted: errors, redirects, no content, look-alikes, other pages, and paths that only look like the check
  record /.env 404 9001
  record /.env 301 9002
  record /.env 200 0 HEAD
  record /.env 200 9003 HEAD
  record /.env 204 0
  record /.environment 200 9004
  record /.gitignore 200 9005
  record / 200 9006
  record /x/@vite/client 200 9007
  record /x/admin/@vite/client 200 9009
  record /admin/@vite/client/x 200 9010
  # A service's own log line, not a proxy's
  record /.env 200 9008 GET ',"service":"api"'
} >"$work/in/access.log"
chmod 644 "$work/in/access.log"

docker run -d --name "$container" --user 10001 -v "$work/in:/in:ro" -v "$work/out:/out" \
  -v "$config:/etc/probe-answers.yaml:ro" -v "${here}/probe-answers.yaml:/etc/test.yaml:ro" \
  "$image" --config=/etc/probe-answers.yaml --config=/etc/test.yaml >/dev/null || exit 1
for _ in $(seq 1 40); do [[ -s "$work/out/metrics.json" ]] && break; sleep 0.5; done
sleep 1
[[ -s "$work/out/metrics.json" ]] || { echo "FAIL nothing was counted: $(docker logs "$container" 2>&1 | tail -3)"; exit 1; }

python3 - "$work/out/metrics.json" <<'CHECK'
import json, sys

counts = {}
for line in open(sys.argv[1]):
    for resource in json.loads(line)["resourceMetrics"]:
        product = {a["key"]: a["value"].get("stringValue") for a in resource["resource"].get("attributes", [])}.get("product")
        for scope in resource["scopeMetrics"]:
            for metric in scope["metrics"]:
                assert metric["sum"]["aggregationTemporality"] == 2, "not cumulative"
                for point in metric["sum"]["dataPoints"]:
                    labels = {a["key"]: a["value"] for a in point["attributes"]}
                    assert set(labels) == {"host", "path.kind", "status", "bytes"}, sorted(labels)
                    key = (metric["name"], product, *(labels[k].get("stringValue") for k in ("host", "path.kind", "status", "bytes")))
                    counts[key] = float(point.get("asInt", point.get("asDouble", 0)))

want = {
    ("/@vite/client", "200", "397"): (1, "the site's fallback page"),
    ("/.env", "200", "397"): (2, "scans answered with the fallback page"),
    ("/@vite/client", "200", "1070"): (1, "the admin panel's fallback page"),
    ("/.env", "200", "1070"): (1, "a scan answered with the admin panel's fallback page"),
    ("/.env", "200", "1204"): (1, "a secrets file under another path"),
    ("/.git/", "206", "100"): (1, "part of a file under /.git/"),
    ("/@fs/", "200", "2001"): (1, "a file from a development server"),
    ("/@id/", "200", "2002"): (1, "a module from a development server"),
    ("/__vite-browser-external", "200", "2003"): (1, "a development server's own module"),
}
failed = False
for (kind, status, size), (count, name) in want.items():
    got = counts.pop(("http.server.edge.probe.answers", "alpha", "site.example", kind, status, size), None)
    ok = got == count
    failed |= not ok
    print(("ok   " if ok else "FAIL ") + name + ("" if ok else f": wanted {count}, got {got}"))
print("FAIL also counted: " + str(counts) if counts else "ok   nothing else is counted")
sys.exit(failed or bool(counts))
CHECK
