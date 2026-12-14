## MODIFIED Requirements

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

## ADDED Requirements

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
