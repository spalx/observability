## Why

Nobody hears about a backup that fails, stops running or uploads a near-empty file. Each product's backup sidecars
write their outcome only to their own logs, and the one alert that reads those logs covers only products that forward
them, notices nothing for 26 hours and never looks at size. A dump about a thousandth of its usual size once went
unnoticed until a person happened to look. Restoring from such a backup is the moment it would be found.

## What Changes

- A new core service, `backup-monitor`, lists the server's configured object storage buckets every few minutes. Every
  folder that holds backups is found on its own: the newest object's time and size, and the size of the one before
  it, become metrics labelled with the folder and its product. A new backup anywhere in a bucket is watched without
  configuration; a folder can be ignored.
- Alerts, in this server's own rules:
  - `BackupOverdue`: a folder's newest backup is older than its allowed age, 13 hours unless the configuration gives
    the folder another (for example a daily backup).
  - `BackupShrank`: a folder's newest backup is less than half the size of the one before it.
  - `BackupScanFailing`: a bucket can't be listed; `BackupMonitorDown`: the monitor itself stops. Silence never
    passes for health.
- The buckets, their endpoints, credentials, ignored folders, allowed ages and folder-to-product names are per
  machine and untracked; examples are tracked.

## Capabilities

### New Capabilities

- `backup-monitoring`: every backup in the configured buckets is found, and one that is late or far smaller than the
  one before it alerts, naming its product.

### Modified Capabilities

None.

## Impact

A new `services/core/backup-monitor/` (a small Python exporter, its image, compose file and tests),
`infra/docker/prometheus/` (a scrape job and the alert rules), `scripts/inc/` (the service and its checks), `env/`,
the README and CI. One read-only credential per bucket on the server.
