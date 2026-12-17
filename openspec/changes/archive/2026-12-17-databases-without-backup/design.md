## Context

Every folder in a bucket is found by itself. Each host's agent already sends cAdvisor's container metrics, with the
container's name and image, its host as `instance`, and the product.

## Decisions

- **A list of what must exist, and discovery of what isn't listed.** A list alone misses the database someone forgot to
  add, which is the case that matters. Discovery alone can't tell which folder holds which database's backup.
- **The list lives in the monitor's configuration**, beside `ignore` and `max_age`, because it is per server and names
  products.
- **A database is recognised by its image's name**: postgres, postgis, mariadb, mysql, percona or mongo, from any
  registry. An exporter such as `postgres-exporter` doesn't match. A wrong guess costs one line in the list.
- **The comparison is a Prometheus rule.** The monitor exports the databases it knows, and the rule subtracts them from
  the containers seen. The monitor then needs no access to Prometheus or to any host.
- **`DatabaseWithoutBackup` waits an hour**, so a database started for a moment doesn't alert. It is silent while the
  monitor is down, when no database would look listed; `BackupMonitorDown` covers that.
- **A missing backup is reported only once every bucket has been listed**, so a bucket that can't be read isn't taken
  for missing backups.

## Risks / Trade-offs

- [A container is renamed] → it alerts as a new database until the list is updated. The old entry keeps watching the
  backup's folder, so nothing goes unwatched.
- [An image referred to by its id has no name to match] → not found. The backup itself is still watched if listed.
