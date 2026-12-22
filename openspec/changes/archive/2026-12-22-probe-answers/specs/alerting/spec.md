## ADDED Requirements

### Requirement: Answers to the paths scanners probe are counted
The server SHALL count each request a reverse proxy answered with a 2xx status and content, to a path that contains
`/.env`, `/.git/`, `/@fs/`, `/@id/` or `/__vite-browser-external`, or that is `/@vite/client`, as
`http_server_edge_probe_answers_total` with the labels `product`, `host`, `path_kind`, `status` and `bytes`.
`path_kind` SHALL be the matched one of these and never the request's own path. Answers to `HEAD` requests, errors,
redirects and answers without content SHALL NOT be counted. The counts SHALL be made from the masked records.

#### Scenario: A secrets file is served
- **WHEN** alpha's proxy answers `/api/.env.local` on `shop.example.com` with status 200 and 1,204 bytes
- **THEN** `http_server_edge_probe_answers_total{product="alpha", host="shop.example.com", path_kind="/.env",
  status="200", bytes="1204"}` counts it

#### Scenario: Scans that find nothing
- **WHEN** a scanner asks for a thousand different `/.env` paths and each gets a 404
- **THEN** no series is made

#### Scenario: A look-alike path
- **WHEN** a request for `/.environment` or `/.gitignore` is answered with status 200
- **THEN** it is not counted
