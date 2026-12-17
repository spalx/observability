import re
from dataclasses import dataclass, field
from datetime import timedelta
from fnmatch import fnmatchcase
from pathlib import Path

import yaml

_DURATION = re.compile(r"^(\d+)([smhd])$")
_UNITS = {"s": "seconds", "m": "minutes", "h": "hours", "d": "days"}
_TOP_LEVEL = {"scan_interval", "default_max_age", "max_age", "ignore", "groups", "products", "buckets", "expected"}
_EXPECTED_KEYS = {"backup", "database", "no_backup"}
_BUCKET_KEYS = {"name", "endpoint", "region", "access_key_id_env", "secret_access_key_env"}


def parse_duration(text: str) -> timedelta:
    match = _DURATION.match(str(text).strip())
    if not match:
        raise ValueError(f"not a duration such as 30m, 13h or 2d: {text!r}")
    return timedelta(**{_UNITS[match.group(2)]: int(match.group(1))})


@dataclass
class Rules:
    default_max_age: timedelta = timedelta(hours=13)
    # Folder patterns, in order: the first that matches gives the folder's allowed age.
    max_age: dict[str, timedelta] = field(default_factory=dict)
    ignore: list[str] = field(default_factory=list)
    # Folder patterns whose every subfolder is one backup, named after the shortest folder that matches.
    groups: list[str] = field(default_factory=list)
    # A folder's first path segment, mapped to the product it belongs to; unmapped, the segment is the product.
    products: dict[str, str] = field(default_factory=dict)


@dataclass
class Bucket:
    name: str
    endpoint: str | None = None
    region: str | None = None
    # The names of the environment variables holding the credential, never the credential itself.
    access_key_id_env: str | None = None
    secret_access_key_env: str | None = None


@dataclass(frozen=True)
class Database:
    # A database's container, as the host's container metrics label it.
    product: str
    instance: str
    name: str

    def __str__(self) -> str:
        return f"{self.product}/{self.instance}/{self.name}"


@dataclass(frozen=True)
class Expected:
    # The folder of a backup that must exist, the database it is of, or why a database has none.
    backup: str | None = None
    database: Database | None = None
    no_backup: str | None = None


@dataclass
class Config:
    scan_interval: timedelta = timedelta(minutes=5)
    rules: Rules = field(default_factory=Rules)
    buckets: list[Bucket] = field(default_factory=list)
    expected: list[Expected] = field(default_factory=list)


def _refuse_unknown(found: dict, allowed: set[str], where: str) -> None:
    unknown = sorted(set(found) - allowed)
    if unknown:
        raise ValueError(f"unknown setting in {where}: {', '.join(unknown)}")


def _bucket(raw: dict) -> Bucket:
    if not isinstance(raw, dict) or not raw.get("name"):
        raise ValueError("every bucket needs a name")
    _refuse_unknown(raw, _BUCKET_KEYS, f"bucket {raw['name']}")
    return Bucket(**{key: str(value) for key, value in raw.items()})


def _database(text: str) -> Database:
    parts = text.split("/")
    if len(parts) != 3 or not all(parts):
        raise ValueError(f"not a database container as <product>/<host>/<container>: {text!r}")
    return Database(*parts)


def _expected(raw: object) -> Expected:
    if not isinstance(raw, dict) or not raw:
        raise ValueError(f"not an expected backup or database: {raw!r}")
    _refuse_unknown(raw, _EXPECTED_KEYS, f"expected {raw.get('backup') or raw.get('database')}")
    backup, database, reason = (str(raw.get(key) or "") for key in ("backup", "database", "no_backup"))
    if reason and not database:
        raise ValueError(f"no_backup without the database it is about: {reason!r}")
    if bool(backup) == bool(reason):
        raise ValueError(f"expected {database or raw!r} needs either its backup's folder or a no_backup reason")
    return Expected(backup=backup or None, database=_database(database) if database else None, no_backup=reason or None)


def _all_expected(raw: list, rules: Rules) -> list[Expected]:
    entries = [_expected(entry) for entry in raw]
    seen = set()
    for entry in entries:
        for value in (entry.backup, entry.database):
            if value and value in seen:
                raise ValueError(f"expected twice: {value}")
            seen.add(value)
        # Never listed, so it would be missing for good.
        if entry.backup and any(fnmatchcase(entry.backup, pattern) for pattern in rules.ignore):
            raise ValueError(f"expected and ignored: {entry.backup}")
    return entries


def load_config(path: Path) -> Config:
    raw = yaml.safe_load(Path(path).read_text()) or {}
    _refuse_unknown(raw, _TOP_LEVEL, str(path))
    rules = Rules(
        default_max_age=parse_duration(raw.get("default_max_age", "13h")),
        max_age={str(pattern): parse_duration(age) for pattern, age in (raw.get("max_age") or {}).items()},
        ignore=[str(pattern) for pattern in raw.get("ignore") or []],
        groups=[str(pattern) for pattern in raw.get("groups") or []],
        products={str(segment): str(product) for segment, product in (raw.get("products") or {}).items()},
    )
    return Config(
        scan_interval=parse_duration(raw.get("scan_interval", "5m")),
        rules=rules,
        buckets=[_bucket(bucket) for bucket in raw.get("buckets") or []],
        expected=_all_expected(raw.get("expected") or [], rules),
    )
