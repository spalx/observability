from collections.abc import Iterable
from dataclasses import dataclass
from datetime import datetime, timedelta
from fnmatch import fnmatchcase

from backup_monitor.config import Rules


@dataclass(frozen=True)
class StoredObject:
    key: str
    last_modified: datetime
    size: int


@dataclass(frozen=True)
class Backup:
    folder: str
    product: str
    last_modified: datetime
    last_size: int
    previous_size: int | None
    max_age: timedelta


def _allowed_age(folder: str, rules: Rules) -> timedelta:
    for pattern, age in rules.max_age.items():
        if fnmatchcase(folder, pattern):
            return age
    return rules.default_max_age


def _group(folder: str, rules: Rules) -> str | None:
    segments = folder.split("/")
    for depth in range(1, len(segments) + 1):
        ancestor = "/".join(segments[:depth])
        if any(fnmatchcase(ancestor, pattern) for pattern in rules.groups):
            return ancestor
    return None


def product_of(folder: str, rules: Rules) -> str:
    segment = folder.split("/", 1)[0]
    return rules.products.get(segment, segment)


def summarize(objects: Iterable[StoredObject], rules: Rules) -> list[Backup]:
    folders: dict[str, list[StoredObject]] = {}
    groups: set[str] = set()
    for stored in objects:
        folder, _, name = stored.key.rpartition("/")
        # A file at the bucket's root belongs to no backup, and a key ending in a slash only marks a folder.
        if not folder or not name:
            continue
        if any(fnmatchcase(folder, pattern) for pattern in rules.ignore):
            continue
        group = _group(folder, rules)
        if group:
            groups.add(group)
        folders.setdefault(group or folder, []).append(stored)

    backups = []
    for folder, stored in sorted(folders.items()):
        # Within one second the name decides: the backup images name each file after its time.
        newest_first = sorted(stored, key=lambda item: (item.last_modified, item.key), reverse=True)
        backups.append(
            Backup(
                folder=folder,
                product=product_of(folder, rules),
                last_modified=newest_first[0].last_modified,
                last_size=newest_first[0].size,
                # A group's files are separate files, not successive copies, so their sizes aren't compared.
                previous_size=newest_first[1].size if len(newest_first) > 1 and folder not in groups else None,
                max_age=_allowed_age(folder, rules),
            )
        )
    return backups
