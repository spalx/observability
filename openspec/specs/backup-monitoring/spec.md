# backup-monitoring Specification

## Purpose
Every backup in the server's buckets is watched, and one that is late, far smaller than the one before it or never
arrived alerts, naming its product. So does a database nobody backs up.

## Requirements

### Requirement: Every backup in a configured bucket is watched
The backup monitor SHALL list every bucket in the server's untracked configuration at a fixed interval. Every folder
that directly holds objects SHALL be watched as one backup: its newest object's time and size, and the size of the
object before it when there is one. A folder under a group pattern SHALL instead be part of that group's backup. A
folder SHALL be found without being named in the configuration, so a backup added later is watched from its first
upload. A folder matching one of the configuration's ignore patterns SHALL not be watched. Each watched folder SHALL
carry the `product` label: the folder's first path segment, or the product the configuration maps that segment to.

#### Scenario: A new backup appears
- **WHEN** a sidecar uploads its first dump to `alpha/orders/` in a configured bucket
- **THEN** within one scan the monitor reports a backup for folder `alpha/orders` with `product="alpha"`

#### Scenario: An ignored folder
- **WHEN** the configuration ignores `alpha/old-*` and the bucket holds `alpha/old-reports/`
- **THEN** the monitor reports no backup for `alpha/old-reports`

#### Scenario: A segment mapped to a product
- **WHEN** the configuration maps the segment `a1` to the product `alpha`
- **THEN** backups under `a1/` carry `product="alpha"`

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

### Requirement: A backup far smaller than the one before it alerts
When a watched folder's newest object is less than half the size of the object before it, `BackupShrank` SHALL fire
naming the product and folder, with both sizes. It SHALL resolve once a newer backup is at least half the size of the
one before it.

#### Scenario: A near-empty dump
- **WHEN** the newest dump in `alpha/orders/` is 40 KB and the one before it 40 MB
- **THEN** `BackupShrank` fires with `product="alpha"` and `folder="alpha/orders"`

#### Scenario: Normal variation
- **WHEN** the newest dump is 38 MB and the one before it 40 MB
- **THEN** `BackupShrank` doesn't fire

### Requirement: A monitor that can't see the backups alerts
When a configured bucket can't be listed for 30 minutes, `BackupScanFailing` SHALL fire naming the bucket. When
Prometheus can't scrape the monitor for 15 minutes, `BackupMonitorDown` SHALL fire. A broken monitor SHALL never look
like healthy backups.

#### Scenario: A revoked credential
- **WHEN** a bucket's credential stops working
- **THEN** after 30 minutes `BackupScanFailing` fires naming that bucket

#### Scenario: The monitor stops
- **WHEN** the monitor's container is stopped
- **THEN** after 15 minutes `BackupMonitorDown` fires

### Requirement: Files spread over dated folders are watched as one backup
Every folder at or under the shortest folder matching one of the configuration's group patterns SHALL be watched as
one backup, named after that shortest folder. Its newest object SHALL be the newest in all those folders, judged
against the allowed age for the group's name. A group SHALL report no previous size, so `BackupShrank` never fires
for it.

#### Scenario: A new month's folder
- **WHEN** the configuration groups `alpha/archive/*`, and the bucket holds `alpha/archive/a/2026/12/` and, from the
  first of the month, `alpha/archive/a/2027/01/`
- **THEN** the monitor reports one backup `alpha/archive/a`, whose newest object is the newest in January's folder,
  and none for either month's folder

#### Scenario: A group stops
- **WHEN** the configuration groups `alpha/archive/*` and allows it 26 hours, and no file has reached any folder under
  `alpha/archive/a/` for 27 hours
- **THEN** `BackupOverdue` fires with `folder="alpha/archive/a"`

#### Scenario: Files of different sizes
- **WHEN** a group's newest file is a tenth of the size of the one before it
- **THEN** `BackupShrank` doesn't fire for the group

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

### Requirement: A database nobody backs up alerts
Every running container whose image is a database's SHALL be known to the configuration, by its product, host and name,
with either the folder of its backup or the reason it has none. `DatabaseWithoutBackup` SHALL fire for a database
container that has run for an hour and isn't known, naming the product, host and container. It SHALL not fire while the
monitor can't be scraped.

#### Scenario: A new database
- **WHEN** a `postgres:18` container `orders-db-1` starts on alpha's host `prod`, and no entry names it
- **THEN** after an hour `DatabaseWithoutBackup` fires with `product="alpha"`, `instance="prod"` and `name="orders-db-1"`

#### Scenario: No backup on purpose
- **WHEN** an entry names that container and gives the reason it has no backup
- **THEN** no alert fires for it

#### Scenario: An exporter
- **WHEN** a `prometheuscommunity/postgres-exporter` container runs and no entry names it
- **THEN** no alert fires for it

#### Scenario: An entry that decides nothing
- **WHEN** an entry names a database and gives neither a backup nor a reason
- **THEN** the monitor refuses to start, naming the database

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
