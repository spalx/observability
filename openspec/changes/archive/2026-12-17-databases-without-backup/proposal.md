## Why

The monitor finds a backup by its first upload. A backup that has never worked uploads nothing, so it is never found and
never late: one failed on every run for weeks, and nobody was told. A database nobody set a backup up for looks the same.

## What Changes

- The configuration gets `expected`: the backups that must exist. `BackupMissing` fires when one has no file.
- An entry can name the database container its backup is of. `DatabaseWithoutBackup` fires for every running database
  container no entry names, found from the hosts' container metrics. A new database alerts until someone decides.
- An entry can say a database has no backup on purpose, with the reason. It then doesn't alert.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `backup-monitoring`: a backup that never arrived and a database nobody backs up both alert.

## Non-goals

- Finding databases on hosts that run no agent. Their backups can still be listed, so one that never arrives alerts.
- Queues and caches such as Redis, and databases that don't run in a container.

## Impact

`services/core/backup-monitor/` (configuration, scanner and tests), its `config.yaml.example`, the backup alert rules
and their tests, and the README. A server with no `expected` gets `DatabaseWithoutBackup` for every database it sees, so
fill the list in before deploying.
