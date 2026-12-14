## Why

Some backups are many files, not one dump per run, and spread over dated folders, such as one folder per month. The
monitor treats each folder as one backup, so such a backup can't be watched. Every month its last folder goes quiet
and looks overdue for good. Its files differ in size by nature, so the size comparison fires on normal days. Ignoring
it is the only option today, and an ignored backup that stops raises nothing.

## What Changes

- The configuration gets `groups`: folder patterns whose every subfolder is watched as one backup, named after the
  shortest folder that matches. For example `archive/*` makes `archive/a/2026/12/` and `archive/a/2027/01/` the one
  backup `archive/a`.
- A group's newest file is judged against its allowed age, like any backup. A group reports no previous size, so
  `BackupShrank` never fires for it: its files are separate files, not successive copies.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `backup-monitoring`: folders under a group pattern are watched as one backup, with no size comparison.

## Impact

`services/core/backup-monitor/` (configuration, grouping and tests), its `config.yaml.example`, and the README.
