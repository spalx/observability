from datetime import timedelta

import pytest

from backup_monitor.config import Database, Expected, load_config, parse_duration


@pytest.mark.parametrize(
    "text, expected",
    [
        ("13h", timedelta(hours=13)),
        ("30m", timedelta(minutes=30)),
        ("2d", timedelta(days=2)),
        ("90s", timedelta(seconds=90)),
    ],
)
def test_durations(text, expected):
    assert parse_duration(text) == expected


@pytest.mark.parametrize("text", ["", "13", "h", "1w", "-1h"])
def test_a_bad_duration_is_refused(text):
    with pytest.raises(ValueError):
        parse_duration(text)


def test_a_full_config(tmp_path):
    path = tmp_path / "config.yaml"
    path.write_text(
        """
scan_interval: 10m
default_max_age: 14h
max_age:
  "*/uploads": 25h
ignore: ["archive/*"]
groups: ["cdr/*"]
products: {a1: alpha}
buckets:
  - name: backups
    endpoint: https://storage.example.com
    region: eu-central-1
    access_key_id_env: BACKUPS_KEY_ID
    secret_access_key_env: BACKUPS_SECRET
"""
    )

    config = load_config(path)

    assert config.scan_interval == timedelta(minutes=10)
    assert config.rules.default_max_age == timedelta(hours=14)
    assert config.rules.max_age == {"*/uploads": timedelta(hours=25)}
    assert config.rules.ignore == ["archive/*"]
    assert config.rules.groups == ["cdr/*"]
    assert config.rules.products == {"a1": "alpha"}
    [bucket] = config.buckets
    assert (bucket.name, bucket.endpoint, bucket.region) == ("backups", "https://storage.example.com", "eu-central-1")
    assert (bucket.access_key_id_env, bucket.secret_access_key_env) == ("BACKUPS_KEY_ID", "BACKUPS_SECRET")


def test_defaults_and_no_buckets(tmp_path):
    path = tmp_path / "config.yaml"
    path.write_text("buckets: []\n")

    config = load_config(path)

    assert config.scan_interval == timedelta(minutes=5)
    assert config.rules.default_max_age == timedelta(hours=13)
    assert config.buckets == []


def test_a_bucket_without_a_name_is_refused(tmp_path):
    path = tmp_path / "config.yaml"
    path.write_text("buckets:\n  - endpoint: https://storage.example.com\n")

    with pytest.raises(ValueError, match="name"):
        load_config(path)


def test_an_unknown_setting_is_refused(tmp_path):
    path = tmp_path / "config.yaml"
    path.write_text("buckets: []\nmax_ages: {}\n")

    with pytest.raises(ValueError, match="max_ages"):
        load_config(path)


def write_expected(tmp_path, entries, extra=""):
    path = tmp_path / "config.yaml"
    path.write_text(f"expected:\n{entries}\n{extra}")
    return path


def test_expected_backups_and_databases(tmp_path):
    path = write_expected(
        tmp_path,
        """
  - backup: alpha/orders
    database: alpha/prod/orders-db-1
  - backup: alpha/uploads
  - database: alpha/prod/cache-db-1
    no_backup: rebuilt from the archive
""",
    )

    orders, uploads, cache = load_config(path).expected

    assert orders == Expected(backup="alpha/orders", database=Database("alpha", "prod", "orders-db-1"))
    assert uploads == Expected(backup="alpha/uploads")
    assert cache == Expected(database=Database("alpha", "prod", "cache-db-1"), no_backup="rebuilt from the archive")


@pytest.mark.parametrize(
    "entries, message",
    [
        ("  - database: alpha/prod/db-1", "alpha/prod/db-1"),
        ("  - {database: alpha/prod/db-1, no_backup: ''}", "alpha/prod/db-1"),
        ("  - {backup: alpha/db, database: alpha/prod/db-1, no_backup: rebuilt}", "alpha/prod/db-1"),
        ("  - {no_backup: rebuilt}", "no_backup"),
        ("  - {backup: alpha/db, database: db-1}", "db-1"),
        ("  - {backup: alpha/db, database: alpha//db-1}", "alpha//db-1"),
        ("  - {backup: alpha/db, container: db-1}", "container"),
        ("  - alpha/db", "alpha/db"),
        ("  - {backup: alpha/db}\n  - {backup: alpha/db}", "alpha/db"),
        (
            "  - {backup: alpha/a, database: alpha/prod/db-1}\n  - {backup: alpha/b, database: alpha/prod/db-1}",
            "alpha/prod/db-1",
        ),
    ],
)
def test_an_expected_entry_that_decides_nothing_or_twice_is_refused(tmp_path, entries, message):
    with pytest.raises(ValueError, match=message):
        load_config(write_expected(tmp_path, entries))


def test_an_expected_backup_that_is_ignored_is_refused(tmp_path):
    path = write_expected(tmp_path, "  - backup: alpha/old-db", 'ignore: ["alpha/old-*"]')

    with pytest.raises(ValueError, match="alpha/old-db"):
        load_config(path)
