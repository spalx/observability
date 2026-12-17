## ADDED Requirements

### Requirement: An expected backup that isn't there alerts
The configuration SHALL list the backups that must exist, each by its folder. When every configured bucket has been
listed at least once and no bucket holds a file for an expected backup, `BackupMissing` SHALL fire after 15 minutes,
naming the product and folder. It SHALL resolve once a file appears. An expected backup that an ignore pattern matches
SHALL be refused at start.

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
