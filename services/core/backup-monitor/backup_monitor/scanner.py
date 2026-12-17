import logging
import os
import threading
import time
from collections.abc import Callable, Iterator, Mapping
from dataclasses import dataclass

import boto3
from botocore.client import BaseClient
from botocore.config import Config as BotoConfig
from prometheus_client.core import GaugeMetricFamily

from backup_monitor.config import Bucket, Config
from backup_monitor.folders import Backup, StoredObject, product_of, summarize

log = logging.getLogger(__name__)

_BOTO_CONFIG = BotoConfig(connect_timeout=10, read_timeout=60, retries={"max_attempts": 3, "mode": "standard"})


@dataclass
class _BucketState:
    backups: list[Backup]
    success: bool
    # The time of the last scan that listed the bucket in full; None until one has.
    listed_at: float | None


class Scanner:
    # A Prometheus collector serving the last scan, so no scrape waits on object storage.

    def __init__(
        self,
        config: Config,
        environ: Mapping[str, str] = os.environ,
        clock: Callable[[], float] = time.time,
    ):
        self._config = config
        self._environ = environ
        self._clock = clock
        self._lock = threading.Lock()
        self._state: dict[str, _BucketState] = {}

    def _client(self, bucket: Bucket) -> BaseClient:
        credential = {}
        for setting, env_name in (
            ("aws_access_key_id", bucket.access_key_id_env),
            ("aws_secret_access_key", bucket.secret_access_key_env),
        ):
            if env_name:
                if not self._environ.get(env_name):
                    raise RuntimeError(f"the environment variable {env_name} is not set")
                credential[setting] = self._environ[env_name]
        return boto3.client(
            "s3", endpoint_url=bucket.endpoint, region_name=bucket.region, config=_BOTO_CONFIG, **credential
        )

    def _list(self, bucket: Bucket) -> list[StoredObject]:
        objects = []
        for page in self._client(bucket).get_paginator("list_objects_v2").paginate(Bucket=bucket.name):
            for item in page.get("Contents", []):
                objects.append(StoredObject(key=item["Key"], last_modified=item["LastModified"], size=item["Size"]))
        return objects

    def scan(self) -> None:
        for bucket in self._config.buckets:
            previous = self._state.get(bucket.name)
            try:
                backups = summarize(self._list(bucket), self._config.rules)
                state = _BucketState(backups=backups, success=True, listed_at=self._clock())
            except Exception as error:  # noqa: BLE001 - any failure of one bucket must not stop the others
                log.error("Listing bucket %s failed: %s", bucket.name, error)
                state = _BucketState(
                    backups=previous.backups if previous else [],
                    success=False,
                    listed_at=previous.listed_at if previous else None,
                )
            with self._lock:
                self._state[bucket.name] = state

    def _known_databases(self) -> Iterator[GaugeMetricFamily]:
        databases = [entry.database for entry in self._config.expected if entry.database]
        if not databases:
            return
        known = GaugeMetricFamily(
            "backup_database_known",
            "1 for a database container whose backup, or the reason it has none, is configured",
            labels=["product", "instance", "name"],
        )
        for database in databases:
            known.add_metric([database.product, database.instance, database.name], 1)
        yield known

    def _missing_backups(self, state: Mapping[str, _BucketState]) -> Iterator[GaugeMetricFamily]:
        folders = [entry.backup for entry in self._config.expected if entry.backup]
        # A bucket never listed may hold them.
        if not folders or any(bucket_state.listed_at is None for bucket_state in state.values()):
            return
        found = {backup.folder for bucket_state in state.values() for backup in bucket_state.backups}
        missing = GaugeMetricFamily(
            "backup_missing", "1 when no bucket holds a file of an expected backup", labels=["folder", "product"]
        )
        for folder in folders:
            missing.add_metric([folder, product_of(folder, self._config.rules)], 0 if folder in found else 1)
        yield missing

    def collect(self) -> Iterator[GaugeMetricFamily]:
        yield from self._known_databases()
        with self._lock:
            state = dict(self._state)
        if not state:
            return
        # The first scan is still running.
        if len(state) == len(self._config.buckets):
            yield from self._missing_backups(state)

        folder_labels = ["bucket", "folder", "product"]
        last_timestamp = GaugeMetricFamily(
            "backup_last_timestamp_seconds",
            "When the folder's newest backup was stored, in Unix seconds",
            labels=folder_labels,
        )
        last_size = GaugeMetricFamily(
            "backup_last_size_bytes", "Size of the folder's newest backup", labels=folder_labels
        )
        previous_size = GaugeMetricFamily(
            "backup_previous_size_bytes", "Size of the backup before the folder's newest", labels=folder_labels
        )
        max_age = GaugeMetricFamily(
            "backup_max_age_seconds",
            "How old the folder's newest backup may be before it is overdue",
            labels=folder_labels,
        )
        success = GaugeMetricFamily(
            "backup_scan_success", "1 when the bucket's last scan listed it in full", labels=["bucket"]
        )
        listed_at = GaugeMetricFamily(
            "backup_scan_timestamp_seconds",
            "When the bucket was last listed in full, in Unix seconds",
            labels=["bucket"],
        )

        for name, bucket_state in sorted(state.items()):
            success.add_metric([name], 1 if bucket_state.success else 0)
            if bucket_state.listed_at is not None:
                listed_at.add_metric([name], bucket_state.listed_at)
            for backup in bucket_state.backups:
                labels = [name, backup.folder, backup.product]
                last_timestamp.add_metric(labels, backup.last_modified.timestamp())
                last_size.add_metric(labels, backup.last_size)
                if backup.previous_size is not None:
                    previous_size.add_metric(labels, backup.previous_size)
                max_age.add_metric(labels, backup.max_age.total_seconds())

        yield from (last_timestamp, last_size, previous_size, max_age, success, listed_at)
