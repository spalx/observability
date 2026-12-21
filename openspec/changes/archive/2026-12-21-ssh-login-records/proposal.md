## Why

Each host keeps its SSH logins in its own `/var/log/auth.log`. Only that host has them: whoever gets root there can
delete them, and finding who logged in where means opening each host. A copy on this server survives the host.

## What Changes

- The agent reads the host's `/var/log/auth.log` and sends each SSH login result to this server: a successful login, a
  failed attempt and an attempt for a user that doesn't exist. Every other line stays on the host.
- Each record carries the result, the user, the source address and port, and the method, as attributes; `service.name`
  is `sshd`. Addresses are kept as they are: the sources are staff and attackers, and the copy exists to trace an
  attacker.
- This server reads its own `auth.log` the same way, into its own index.
- The README gains a written step: finding one address's logins on every host.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `host-agent`: every host's SSH login results reach this server.

## Impact

- `agent/ssh-logins.yaml` (the receiver, shared by the agent and this server), `agent/config.yaml`, `agent/Dockerfile`,
  `agent/compose.yml` (`/var/log` read-only, the log files' group), `infra/docker/otel-collector/central.yaml` and
  `compose.yml`, a test, README. No shared service changes.
- Measured on 2026-12-21: up to 2.6 MB of such lines a day on the busiest host, almost all failed attempts from
  scanners; a few GB over 30 days for every host.
