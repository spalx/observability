from datetime import timedelta

import boto3
import pytest
from moto import mock_aws
from prometheus_client import CollectorRegistry, generate_latest
from prometheus_client.parser import text_string_to_metric_families

from backup_monitor.config import Bucket, Config, Database, Expected, Rules
from backup_monitor.scanner import Scanner

ENV = {"KEY_ID": "testing", "SECRET": "testing"}


def bucket(name):
    return Bucket(name=name, region="us-east-1", access_key_id_env="KEY_ID", secret_access_key_env="SECRET")


def samples(scanner):
    registry = CollectorRegistry()
    registry.register(scanner)
    found = {}
    for family in text_string_to_metric_families(generate_latest(registry).decode()):
        for sample in family.samples:
            found[(sample.name, tuple(sorted(sample.labels.items())))] = sample.value
    return found


def value(found, name, /, **labels):
    return found.get((name, tuple(sorted(labels.items()))))


@pytest.fixture
def s3():
    with mock_aws():
        client = boto3.client(
            "s3", region_name="us-east-1", aws_access_key_id="testing", aws_secret_access_key="testing"
        )
        client.create_bucket(Bucket="backups")
        yield client


def test_a_scan_reports_every_folder_with_its_newest_backup(s3):
    s3.put_object(Bucket="backups", Key="alpha/orders/1.sql.gz", Body=b"x" * 4000)
    s3.put_object(Bucket="backups", Key="alpha/orders/2.sql.gz", Body=b"x" * 4)
    s3.put_object(Bucket="backups", Key="beta/uploads/1.tar.gz.age", Body=b"x" * 10)
    rules = Rules(max_age={"*/uploads": timedelta(hours=25)})
    scanner = Scanner(Config(rules=rules, buckets=[bucket("backups")]), environ=ENV, clock=lambda: 1000.0)

    scanner.scan()
    found = samples(scanner)

    orders = {"bucket": "backups", "folder": "alpha/orders", "product": "alpha"}
    uploads = {"bucket": "backups", "folder": "beta/uploads", "product": "beta"}
    assert value(found, "backup_last_size_bytes", **orders) == 4
    assert value(found, "backup_previous_size_bytes", **orders) == 4000
    assert value(found, "backup_last_timestamp_seconds", **orders) > 0
    assert value(found, "backup_max_age_seconds", **orders) == 13 * 3600
    assert value(found, "backup_max_age_seconds", **uploads) == 25 * 3600
    assert value(found, "backup_previous_size_bytes", **uploads) is None
    assert value(found, "backup_scan_success", bucket="backups") == 1
    assert value(found, "backup_scan_timestamp_seconds", bucket="backups") == 1000.0


def test_a_scan_reads_every_page_of_a_large_bucket(s3):
    for n in range(1005):
        s3.put_object(Bucket="backups", Key=f"alpha/f{n // 500}/{n}.sql.gz", Body=b"x")
    scanner = Scanner(Config(buckets=[bucket("backups")]), environ=ENV)

    scanner.scan()

    folders = {labels for (name, labels) in samples(scanner) if name == "backup_last_size_bytes"}
    assert len(folders) == 3


def test_a_bucket_that_cant_be_listed_reports_failure_and_keeps_its_last_folders(s3):
    s3.put_object(Bucket="backups", Key="alpha/orders/1.sql.gz", Body=b"x")
    times = iter([1000.0, 2000.0])
    scanner = Scanner(Config(buckets=[bucket("backups")]), environ=ENV, clock=lambda: next(times))
    scanner.scan()

    s3.delete_object(Bucket="backups", Key="alpha/orders/1.sql.gz")
    s3.delete_bucket(Bucket="backups")
    scanner.scan()
    found = samples(scanner)

    assert value(found, "backup_scan_success", bucket="backups") == 0
    assert value(found, "backup_scan_timestamp_seconds", bucket="backups") == 1000.0
    orders = {"bucket": "backups", "folder": "alpha/orders", "product": "alpha"}
    assert value(found, "backup_last_size_bytes", **orders) == 1


def test_a_missing_credential_fails_only_its_bucket(s3):
    s3.create_bucket(Bucket="other")
    s3.put_object(Bucket="other", Key="beta/db/1.sql.gz", Body=b"x")
    broken = Bucket(name="backups", region="us-east-1", access_key_id_env="UNSET", secret_access_key_env="UNSET")
    scanner = Scanner(Config(buckets=[broken, bucket("other")]), environ=ENV)

    scanner.scan()
    found = samples(scanner)

    assert value(found, "backup_scan_success", bucket="backups") == 0
    assert value(found, "backup_scan_success", bucket="other") == 1


def test_before_the_first_scan_nothing_is_reported():
    scanner = Scanner(Config(buckets=[bucket("backups")]), environ=ENV)

    assert samples(scanner) == {}


def test_a_bucket_without_credential_names_uses_the_default_credential_chain(
    s3, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    s3.put_object(Bucket="backups", Key="alpha/orders/1.sql.gz", Body=b"x")
    scanner = Scanner(Config(buckets=[Bucket(name="backups", region="us-east-1")]), environ={})

    scanner.scan()

    assert value(samples(scanner), "backup_scan_success", bucket="backups") == 1


def test_a_scan_reports_one_backup_per_group_across_month_folders(s3) -> None:
    s3.put_object(Bucket="backups", Key="alpha/archive/a/2026/12/x.gz", Body=b"x" * 900)
    s3.put_object(Bucket="backups", Key="alpha/archive/a/2027/01/y.gz", Body=b"x" * 70)
    rules = Rules(groups=["alpha/archive/*"])
    scanner = Scanner(Config(rules=rules, buckets=[bucket("backups")]), environ=ENV)

    scanner.scan()
    found = samples(scanner)

    group = {"bucket": "backups", "folder": "alpha/archive/a", "product": "alpha"}
    folders = {dict(labels)["folder"] for (name, labels) in found if name == "backup_last_size_bytes"}
    assert folders == {"alpha/archive/a"}
    assert value(found, "backup_last_size_bytes", **group) == 70
    assert value(found, "backup_previous_size_bytes", **group) is None


def test_an_expected_backup_is_missing_until_its_first_file(s3):
    s3.put_object(Bucket="backups", Key="alpha/orders/1.sql.gz", Body=b"x")
    s3.put_object(Bucket="backups", Key="a1/archive/x/2026/12/1.gz", Body=b"x")
    expected = [Expected(backup="alpha/orders"), Expected(backup="a1/db"), Expected(backup="a1/archive/x")]
    rules = Rules(products={"a1": "alpha"}, groups=["a1/archive/*"])
    scanner = Scanner(Config(rules=rules, buckets=[bucket("backups")], expected=expected), environ=ENV)

    scanner.scan()
    found = samples(scanner)
    assert value(found, "backup_missing", folder="alpha/orders", product="alpha") == 0
    assert value(found, "backup_missing", folder="a1/archive/x", product="alpha") == 0
    assert value(found, "backup_missing", folder="a1/db", product="alpha") == 1

    s3.put_object(Bucket="backups", Key="a1/db/1.sql.gz", Body=b"x")
    scanner.scan()
    assert value(samples(scanner), "backup_missing", folder="a1/db", product="alpha") == 0


def test_no_backup_is_missing_until_every_bucket_has_been_listed(s3):
    broken = Bucket(name="other", region="us-east-1", access_key_id_env="UNSET", secret_access_key_env="UNSET")
    expected = [Expected(backup="alpha/orders")]
    scanner = Scanner(Config(buckets=[bucket("backups"), broken], expected=expected), environ=ENV)

    scanner.scan()

    assert value(samples(scanner), "backup_missing", folder="alpha/orders", product="alpha") is None


def test_a_bucket_that_stops_answering_makes_no_backup_missing(s3):
    s3.put_object(Bucket="backups", Key="alpha/orders/1.sql.gz", Body=b"x")
    scanner = Scanner(Config(buckets=[bucket("backups")], expected=[Expected(backup="alpha/orders")]), environ=ENV)
    scanner.scan()

    s3.delete_object(Bucket="backups", Key="alpha/orders/1.sql.gz")
    s3.delete_bucket(Bucket="backups")
    scanner.scan()

    assert value(samples(scanner), "backup_missing", folder="alpha/orders", product="alpha") == 0


def test_every_known_database_is_reported_with_or_without_a_backup():
    expected = [
        Expected(backup="alpha/orders", database=Database("alpha", "prod", "orders-db-1")),
        Expected(database=Database("beta", "web", "cache-db-1"), no_backup="rebuilt"),
        Expected(backup="alpha/uploads"),
    ]
    scanner = Scanner(Config(buckets=[bucket("backups")], expected=expected), environ=ENV)

    found = samples(scanner)

    assert value(found, "backup_database_known", product="alpha", instance="prod", name="orders-db-1") == 1
    assert value(found, "backup_database_known", product="beta", instance="web", name="cache-db-1") == 1
    assert len(found) == 2
