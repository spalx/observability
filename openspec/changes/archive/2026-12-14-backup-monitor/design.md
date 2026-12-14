## Context

Backups across the products are taken by sidecars that each upload one file per run to S3-compatible object storage,
as `<prefix>/<name>/<timestamp>.<ext>` (database dumps every 12 hours, file archives daily). Each folder keeps 14 days
of files. The products' hosts push telemetry here, and this server is the one place every product's alerts are
evaluated. The shared `DatabaseBackupOverdue` rule reads a metric derived from a sidecar's log line. It sees only
products that forward those logs, fires after 26 hours, and knows nothing about size.

The storage itself is the one thing every backup has in common, whatever image, product or host took it.

## Goals / Non-Goals

**Goals:**
- Watch every backup in the configured buckets, including ones added later, with no list of backups to keep up to
  date.
- Tell late backups and near-empty ones apart, and never report a monitor that can't see as healthy.

**Non-Goals:**
- Proving a backup restores. That needs a restore drill, not a listing.
- A folder whose objects are all deleted at once. Its series disappears rather than going stale. Sidecars delete only
  files older than their retention, and only while they still upload, so this means a person or a credential deleted
  them.
- Backups kept outside object storage, such as server snapshots.
- Replacing `DatabaseBackupOverdue`. It stays in the shared rules for servers without this monitor.

## Decisions

**Find folders by listing, not by configuration.** The monitor groups every object in a bucket by its parent folder.
Configuring each backup would let a new one go unwatched until someone remembered it, which is the gap this closes.
The cost is that a retired backup keeps alerting until its files are deleted or its folder ignored. That is the right
default: a person decides it is retired.

**A small exporter scraped by Prometheus, rather than a rule over pushed metrics or a cron job that sends mail.** The
alerts then reach email and Telegram, grouped by product, like every other alert, and Prometheus watches the exporter
through `up`. A cron job would need its own delivery and its own watchdog. The exporter is Python (boto3,
prometheus-client, PyYAML) in its own image, scanning on a timer and serving the last scan's results. A scrape never
waits on object storage.

**Metrics carry facts; rules carry judgement.** Per folder: `backup_last_timestamp_seconds`,
`backup_last_size_bytes`, `backup_previous_size_bytes` (only with two or more objects) and `backup_max_age_seconds`
(the allowed age from the configuration), labelled `bucket`, `folder` and `product`. Per bucket:
`backup_scan_success` and `backup_scan_timestamp_seconds`. The allowed age travels as a metric, so one rule handles
every folder, and the thresholds stay readable in PromQL.

**Thresholds.** An allowed age of 13 hours by default: one 12-hour run plus an hour's slack, so one missed run alerts.
This is the issue's number, and is stricter than the shared 26 hours. File archives taken daily get a pattern, such as
`*/uploads: 25h`, in the configuration. "Far smaller" is under half the previous size. Dumps of a live database don't
halve between runs, and the incident that prompted this was a thousandth.

**The product label comes from the folder.** Prometheus keeps the exporter's labels (`honor_labels: true` on its
scrape job), so alerts group with the product's other alerts. It is the first path segment by default, which is
already each product's prefix. The configuration can map a segment to a product name where they differ.

**Configuration is per machine.** `env/backup-monitor/config.yaml` lists buckets (name, endpoint, region, the names of
the env variables holding the credential), ignore patterns, allowed ages and product mappings. The credentials are in
`env/backup-monitor/.env`. Both are untracked, and examples are tracked. A run refuses to start without the config
file, so Docker never mounts a directory in its place. No bucket configured means no metrics, and nothing else
changes.

## Risks / Trade-offs

- [A credential on this server could delete backups] → Use a key restricted to listing the bucket (a bucket policy
  allowing only `s3:ListBucket`), never the sidecars' write key, where the provider allows it. The monitor only ever
  lists.
- [A sidecar that uploads on time but whose dump is small from the first run] → Not caught by the size rule. The
  existing incident was a sudden drop, which is.
- [Clock skew between the storage and this server] → Ages are measured from the storage's `LastModified` against
  Prometheus's time; skew of minutes is irrelevant against hours.

## Migration Plan

1. Merge, then on the server: copy the examples to `env/backup-monitor/config.yaml` and `.env`. Fill in each bucket the
   products back up to, with a list-only key. Then `scripts/run-service.sh backup-monitor prod` and recreate Prometheus
   for the scrape job and rules.
2. Check that every backup the products take is listed by folder in Prometheus, and that nothing alerts that
   shouldn't. Ignore or set ages for what does.
3. Rollback: stop the service and revert. Nothing else depends on it.
