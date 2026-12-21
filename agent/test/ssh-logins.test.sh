#!/usr/bin/env bash
# Runs the agent's Collector image with ssh-logins.yaml over sample auth.log lines in the three formats hosts write,
# and checks what it sends. Needs Docker and python3.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Docker would mount a missing file as an empty directory.
[[ -f "${here}/../ssh-logins.yaml" ]] || { echo "FAIL agent/ssh-logins.yaml doesn't exist"; exit 1; }
image=$(awk '$1 == "FROM" && $2 ~ /^otel\/opentelemetry-collector-contrib:/ { print $2 }' "${here}/../Dockerfile")
work=$(mktemp -d)
container="ssh-logins-test-$$"
trap 'docker rm -f "$container" >/dev/null 2>&1; rm -rf "$work"' EXIT
mkdir -p "$work/log" "$work/out" "$work/queue"
chmod 777 "$work/out" "$work/queue"
# History from before the first start is never sent.
echo "Dec  1 08:00:00 old-host sshd[1]: Accepted publickey for history from 192.0.2.1 port 1 ssh2" >"$work/log/auth.log"

start() {
  docker run -d --name "$container" --user 10001 \
    -v "${here}/collector.yaml:/etc/otelcol-contrib/config.yaml:ro" \
    -v "${here}/../ssh-logins.yaml:/etc/otelcol-contrib/ssh-logins.yaml:ro" \
    -v "$work/log:/host/var/log:ro" -v "$work/out:/out" -v "$work/queue:/var/lib/otelcol/queue" \
    "$image" >/dev/null || exit 1
  for _ in $(seq 1 60); do
    grep -q "Everything is ready" <<<"$(docker logs "$container" 2>&1)" && { sleep 1; return 0; }
    sleep 0.5
  done
  echo "FAIL the Collector didn't start: $(docker logs "$container" 2>&1 | tail -3)"
  exit 1
}
stop() { docker rm -f "$container" >/dev/null; }
# The day before today, as the 22.04 form writes it, and the same moment in the newer form
classic_day=$(python3 -c 'import datetime as d; print((d.datetime.now(d.timezone.utc) - d.timedelta(days=1)).strftime("%b %e"))')
iso_day=$(python3 -c 'import datetime as d; print((d.datetime.now(d.timezone.utc) - d.timedelta(days=1)).strftime("%Y-%m-%d"))')

start
cat >>"$work/log/auth.log" <<LINES
${classic_day} 20:45:07 old-host sshd[146637]: Accepted publickey for deploy from 198.51.100.7 port 54841 ssh2: RSA SHA256:abc
${iso_day}T20:45:05.502178+00:00 mid-host sshd[1308537]: Failed password for root from 203.0.113.9 port 41022 ssh2
${iso_day}T20:45:06.000001+00:00 new-host sshd-session[3827236]: Invalid user admin from 203.0.113.9 port 42794
${iso_day}T20:45:06.100000+00:00 new-host sshd-session[3827236]: Failed password for invalid user admin from 2001:db8::5 port 42795 ssh2
${iso_day}T20:45:07.000000+00:00 new-host sshd-session[3827240]: pam_unix(sshd:session): session opened for user root(uid=0) by root(uid=0)
${iso_day}T20:45:08.000000+00:00 new-host sudo: deploy : TTY=pts/0 ; PWD=/root ; USER=root ; COMMAND=/usr/bin/ls
${iso_day}T20:45:09.000000+00:00 new-host sshd-session[3827241]: Connection closed by authenticating user root 203.0.113.9 port 4 [preauth]
LINES
sleep 4
stop
# Written while the Collector is down, sent once it is back; the lines before are not sent again
echo "${iso_day}T20:50:00.000000+00:00 new-host sshd-session[3827300]: Accepted password for deploy from 198.51.100.8 port 50000 ssh2" \
  >>"$work/log/auth.log"
start
sleep 3
stop

python3 - "$work/out/records.json" "$iso_day" <<'CHECK'
import json, sys, datetime as d

path, iso_day = sys.argv[1], sys.argv[2]
records = []
try:
    lines = open(path).read().splitlines()
except FileNotFoundError:
    lines = []
for line in lines:
    for resource in json.loads(line).get("resourceLogs", []):
        resource_attrs = {a["key"]: a["value"].get("stringValue") for a in resource["resource"].get("attributes", [])}
        for scope in resource.get("scopeLogs", []):
            for record in scope.get("logRecords", []):
                attrs = {a["key"]: list(a["value"].values())[0] for a in record.get("attributes", [])}
                records.append((resource_attrs, attrs, int(record.get("timeUnixNano", 0)), record["body"]["stringValue"]))

failed = 0
def check(name, ok, detail=""):
    global failed
    print(("ok   " if ok else "FAIL ") + name + ("" if ok else f": {detail}"))
    failed |= not ok

def at(stamp):
    moment = d.datetime.fromisoformat(stamp)
    return int(moment.replace(microsecond=0).timestamp()) * 10**9 + moment.microsecond * 1000

expected = [
    ({"ssh.result": "accepted", "user.name": "deploy", "source.address": "198.51.100.7", "source.port": "54841", "ssh.method": "publickey"},
     at(f"{iso_day}T20:45:07+00:00"), "the 22.04 form, with the current year"),
    ({"ssh.result": "failed", "user.name": "root", "source.address": "203.0.113.9", "source.port": "41022", "ssh.method": "password"},
     at(f"{iso_day}T20:45:05.502178+00:00"), "a failed password, sshd"),
    ({"ssh.result": "invalid_user", "user.name": "admin", "source.address": "203.0.113.9", "source.port": "42794"},
     at(f"{iso_day}T20:45:06.000001+00:00"), "an unknown user, sshd-session"),
    ({"ssh.result": "failed", "user.name": "admin", "source.address": "2001:db8::5", "source.port": "42795", "ssh.method": "password"},
     at(f"{iso_day}T20:45:06.1+00:00"), "a failed password for an unknown user, over IPv6"),
    ({"ssh.result": "accepted", "user.name": "deploy", "source.address": "198.51.100.8", "source.port": "50000", "ssh.method": "password"},
     at(f"{iso_day}T20:50:00+00:00"), "a login written while the Collector was down"),
]
check("five records, nothing else and nothing twice", len(records) == 5, f"{len(records)}: {[r[3] for r in records]}")
for want, stamp, name in expected:
    match = [r for r in records if all(r[1].get(k) == v for k, v in want.items()) and set(r[1]) == set(want)]
    check(name, len(match) == 1 and match[0][2] == stamp,
          f"{[(r[1], r[2]) for r in records if r[1].get('source.port') == want['source.port']]} want time {stamp}")
check("service.name is sshd", records != [] and all(r[0].get("service.name") == "sshd" for r in records))
check("the line is kept as the body", any(r[3].startswith(f"{iso_day}T20:45:05.502178+00:00 mid-host sshd[") for r in records))
sys.exit(failed)
CHECK
