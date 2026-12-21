## 1. Receiver and test

Approved in chat by the user on 2026-12-21 ("Apply").

- [x] 1.1 Test first: `agent/test/ssh-logins.test.sh` runs the pinned Collector image with `agent/ssh-logins.yaml` and a
  file exporter over sample lines (22.04, 24.04 and 26.04 forms; accepted, failed, invalid user, and lines that must
  be dropped) and checks each record's time and attributes. Verify it fails before the receiver exists
  Done 2026-12-21: `agent/test/collector.yaml` includes the receiver as the agent does. It failed before the receiver
  existed; it also checks that a line already in the file at the first start isn't sent, and that a line written while
  the Collector was stopped is sent once, with nothing sent twice
- [x] 1.2 `agent/ssh-logins.yaml`: the `file_log` receiver, filter, router and parsers. Verify the test passes
- [x] 1.3 `agent/config.yaml` includes it and adds it to the logs pipeline; `agent/Dockerfile` copies it;
  `agent/compose.yml` mounts `/var/log` read-only and adds group 4. Verify with `docker compose config` and a local run
  of the agent's image against the test file that a restart sends nothing again
  Done 2026-12-21: the built image's config validates alone and with `extra.yaml.example`; the restart case is the test's,
  with the same receiver and storage

## 2. This server

- [x] 2.1 `infra/docker/otel-collector/central.yaml` includes the receiver in `logs/local`; `compose.yml` mounts the
  file and `/var/log` read-only and adds group 4. Verify with `docker compose config`
  Done 2026-12-21: the shared image has no directory its user can write to, so the receiver's place is in a `tmpfs`
  (design and spec updated). The full config set validates with the shared image and products generated from the
  example env

## 3. Documentation

- [x] 3.1 README: what the agent reads from the host, and a written step for finding one address's logins on every
  host. Search the repository for product names
  Done 2026-12-21: the dotted-path search was checked against this server's index (read-only)

## Verify (2026-12-21)

- The receiver over 9,000 real `auth.log` lines from one host of each format (copied locally, then deleted): 1,933
  records, exactly the login results `grep` counts, each with every field and its time, nothing else
- The Collector warned that `filelog` is a deprecated alias; the receiver is `file_log` now, with no warning left
- A `root:4` file with mode 640 is read as user 10001 with group 4, and refused without it, while the Collector runs on

## 4. Deploy (each step with the user's go-ahead)

- [ ] 4.1 Open the PR; after merge, on each of the 14 hosts with an agent: check that `adm` is group 4, pull, rebuild
  and recreate the agent, and that its `extra.yaml`, if any, doesn't replace the `logs` pipeline; on this server,
  recreate the Collector
- [ ] 4.2 A test login on a sandbox host is found on this server by its address within a minute; a failed attempt with
  a made-up user is found too; the Collector's memory on this server stays as before
