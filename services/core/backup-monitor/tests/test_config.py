from datetime import timedelta

import pytest

from backup_monitor.config import load_config, parse_duration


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
