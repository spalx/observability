## Why

Scanners ask every public site for paths such as `/.env` or `/.git/` all day, and get an error or the site's fallback
page. The access logs reach this server, but nothing tells a real answer, such as a leaked secrets file, from those.

## What Changes

- The Collector counts the proxies' successful answers to the paths scanners probe, by product, site, kind of path,
  status and size, as `http.server.edge.probe.answers`. It counts the answers to `/@vite/client` too: a site with a
  fallback page answers it with that page, so a regular check of it shows the page's size.
- A server's own rule can then alert on an answer of any other size.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `alerting`: the answers to probed paths are counted.

## Impact

- `infra/docker/otel-collector/probe-answers.yaml` and its test, `central.yaml`, `compose.yml`, README. No shared
  service changes. The size and the kind of path are labels, never the path, so a scanner can't make series at will.
