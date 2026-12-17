## ADDED Requirements

### Requirement: A restore test that no longer passes alerts
A file under `restore-test/` SHALL be taken as the result of a passed restore test of the backup whose folder follows in
its path. `RestoreTestOverdue` SHALL fire when the newest is older than its allowed age, or when an expected one has been
missing for 15 minutes, naming the folder. It SHALL resolve once a test passes.

#### Scenario: Tests keep failing
- **WHEN** 30 days are allowed and the newest file in `restore-test/alpha/orders/` is 31 days old
- **THEN** `RestoreTestOverdue` fires with `folder="restore-test/alpha/orders"`, and `BackupOverdue` doesn't

#### Scenario: A test that has never passed
- **WHEN** `restore-test/alpha/orders` is expected and holds no file
- **THEN** `RestoreTestOverdue` fires after 15 minutes, and `BackupMissing` doesn't

## MODIFIED Requirements

### Requirement: A late backup alerts
When a watched folder's newest object is older than its allowed age, `BackupOverdue` SHALL fire naming the product
and folder. The allowed age SHALL be 13 hours, unless the configuration gives a pattern matching the folder another.
The alert SHALL resolve once a newer backup appears. It SHALL not fire for a folder under `restore-test/`.

#### Scenario: Backups stop
- **WHEN** the newest object in `alpha/orders/` is 14 hours old and no allowed age is configured for it
- **THEN** `BackupOverdue` fires with `product="alpha"` and `folder="alpha/orders"`

#### Scenario: A daily backup
- **WHEN** the configuration allows `*/uploads` 25 hours and the newest object in `beta/uploads/` is 20 hours old
- **THEN** `BackupOverdue` doesn't fire for it

### Requirement: An expected backup that isn't there alerts
The configuration SHALL list the backups that must exist, each by its folder. When every configured bucket has been
listed at least once and no bucket holds a file for an expected backup, `BackupMissing` SHALL fire after 15 minutes,
naming the product and folder. It SHALL resolve once a file appears. An expected backup that an ignore pattern matches
SHALL be refused at start. `BackupMissing` SHALL not fire for a folder under `restore-test/`.

#### Scenario: A backup that has never worked
- **WHEN** `alpha/orders` is expected and no file was ever stored in `alpha/orders/`
- **THEN** `BackupMissing` fires with `product="alpha"` and `folder="alpha/orders"`

#### Scenario: The first file arrives
- **WHEN** `BackupMissing` fires for `alpha/orders` and a file is stored in `alpha/orders/`
- **THEN** the alert resolves, and from then on the backup is judged by its age and size

#### Scenario: A bucket that has never been listed
- **WHEN** the monitor starts and a bucket's credential is refused
- **THEN** no expected backup is reported missing, and `BackupScanFailing` fires
