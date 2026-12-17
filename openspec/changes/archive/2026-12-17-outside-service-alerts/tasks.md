## 1. Alerts

- [x] 1.1 Test first: promtool cases for a failing, a slow, a quiet and a normally answering service, sign-ins, own
      and internal hosts, a daily batch, a new host, named and unnamed hosts
- [x] 1.2 The recording rules and both alerts in `infra/docker/prometheus/rules/outside-services.yml`
- [x] 1.3 `env/prometheus/outside-services.yml.example`, and a check that promtool accepts it

## 2. Dashboard

- [x] 2.1 The Outside services dashboard, mounted into Perses, and linted with `percli`

## 3. Checks and docs

- [x] 3.1 README: the alerts, the names file and the dashboard
- [x] 3.2 Replay the rules over real traffic and compare what fires with what happened
- [x] 3.3 Run the server's Prometheus and Perses locally with the new files: the rules load, the dashboard shows data
- [x] 3.4 No product, company, address or issue id in the files, commits or pull request
