## Context

Every host runs rsyslog and writes `/var/log/auth.log`, owned `syslog:adm`, mode 640. Three formats were found on
2026-12-21:

| Hosts | Ubuntu | Line |
|---|---|---|
| 1 | 22.04 | `Dec 21 20:45:07 host sshd[146637]: Accepted publickey for … from … port 54841 ssh2: RSA SHA256:…` |
| 2 | 24.04 | `2026-12-21T20:45:05.502178+00:00 host sshd[1308537]: Accepted publickey for …` |
| 12 | 26.04 | as 24.04, from `sshd-session` |

The 22.04 host's clock is UTC, as are the others. The agent's Collector runs as user 10001 and reads no host files
today. This server's own logs go through its own Collector, not an agent.

The server masks addresses only under keys such as `ip` and in nginx's `client:` field; a plain-text address in a log
line is kept as written.

## Goals / Non-Goals

**Goals:** every host's SSH login results on this server within a minute, searchable by address, and kept like the
product's other logs.

**Non-Goals:** other `auth.log` lines (sessions opened, sudo, PAM), the reverse proxies' logs, alerting on these
records (the SSH new-network alert already does).

## Decisions

**Only login results.** Lines from `sshd` or `sshd-session` starting `Accepted `, `Failed ` or `Invalid user `. On the
busiest host that is 20,000 lines a day, about 2.6 MB; everything else `sshd` writes repeats them or carries no result.
The filter runs on the host, so the rest never leaves it.

**Parsed on the host.** A `file_log` receiver with a router for the two timestamp forms, then one parser for the
message: `ssh.result` (`accepted`, `failed`, `invalid_user`), `user.name`, `source.address`, `source.port` and, where
given, `ssh.method`. None of these names is one the server masks or counts as a request (`status`).

**One receiver definition for both.** `agent/ssh-logins.yaml` holds the receiver. The agent's `config.yaml` and this
server's `central.yaml` each include it with `${file:…}` under `receivers`, and add it to their logs pipeline. The
agent's own command is unchanged, so a host whose `compose.override.yml` replaces it keeps reading `auth.log`.
Alternative: a second `--config` on the agent. Rejected: a host's override replaces the command and would silently
drop it.

**Read-only, by group.** `/var/log` is mounted read-only at `/host/var/log`, the directory rather than the file so the
new file after rotation is seen. The Collector joins group 4 (`adm` on Ubuntu) instead of running as root.

**From the end, remembered.** `start_at: end`, so a first start doesn't send two years of history, with offsets kept
in the agent's `file_storage`, so a restart neither repeats nor skips lines. This server's Collector runs the shared
image, which has no directory its user can write to, so it keeps its place in a `tmpfs` and starts at the end again
after a restart. Its own `auth.log` keeps those lines, and a copy on the same server protects little against someone
with root there. Alternative: a one-shot container that gives a named volume to the Collector's user. Rejected: one
more service for a gap of seconds on one host.

**Addresses as they are.** Decided in chat on 2026-12-21: the sources are staff and attackers, no customer logs in over
SSH, and the copy is for tracing an attacker after the host's own file is gone. A keyed hash would hide where an
attacker came from.

**Tested with the Collector itself.** A test runs the pinned Collector image with the receiver and a file exporter
over sample lines of all three formats and checks the records.

## Risks / Trade-offs

- [A host where `adm` isn't group 4] → The receiver logs a permission error and the host's other telemetry is
  unaffected; the deploy checks the group on each host.
- [Lines written in the instant of rotation] → The receiver follows the renamed file until it is read; a line or two
  may be lost at a weekly rotation.
- [A host's `extra.yaml` that replaces the `logs` pipeline] → Lists replace, so it would drop `file_log/ssh`; the README
  says so, and the deploy checks each host's file.
- [A burst of scanner attempts] → Each line is about 130 bytes; the agent's memory limit and disk queue are as for its
  other logs.
