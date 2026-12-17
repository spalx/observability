## Why

A restore test that stores a small file on each success can be watched like a backup, by the age of that file. But the
backup alerts would then say that a backup is missing or late, when the backup is there and it is the test that no longer
passes.

## What Changes

- Files under `restore-test/` in a bucket are the results of restore tests. `RestoreTestOverdue` fires for one older than
  its allowed age, and for an expected one that isn't there.
- `BackupOverdue` and `BackupMissing` leave them out.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `backup-monitoring`: restore tests that no longer pass alert under their own name.

## Impact

The backup alert rules and their tests, `config.yaml.example` and the README. Nothing changes for a bucket without such
files.
