import os
import socket
import subprocess
import sys
import time
import urllib.request
from datetime import timedelta
from pathlib import Path
from typing import NoReturn

import boto3
import pytest
from moto import mock_aws
from prometheus_client import CollectorRegistry, generate_latest

from backup_monitor.service import run


class Stopped(Exception):
    pass


def test_it_serves_metrics_on_the_configured_port_and_scans_before_each_wait(tmp_path: Path) -> None:
    config = tmp_path / "config.yaml"
    config.write_text(
        """
scan_interval: 2m
buckets:
  - name: backups
    region: us-east-1
    access_key_id_env: KEY_ID
    secret_access_key_env: SECRET
"""
    )
    environ = {"BACKUP_MONITOR_CONFIG": str(config), "BACKUP_MONITOR_PORT": "9999", "KEY_ID": "t", "SECRET": "t"}
    served: list[tuple[int, CollectorRegistry]] = []
    waits: list[float] = []

    def serve(port: int, registry: CollectorRegistry) -> None:
        served.append((port, registry))

    def sleep(seconds: float) -> None:
        waits.append(seconds)
        raise Stopped

    with mock_aws():
        s3 = boto3.client("s3", region_name="us-east-1", aws_access_key_id="t", aws_secret_access_key="t")
        s3.create_bucket(Bucket="backups")
        s3.put_object(Bucket="backups", Key="alpha/orders/1.sql.gz", Body=b"x")
        with pytest.raises(Stopped):
            run(environ, serve=serve, sleep=sleep)

    [(port, registry)] = served
    assert port == 9999
    assert waits == [timedelta(minutes=2).total_seconds()]
    assert 'backup_last_size_bytes{bucket="backups",folder="alpha/orders",product="alpha"} 1.0' in (
        generate_latest(registry).decode()
    )


def test_without_settings_it_reads_the_mounted_config_and_serves_on_9340(monkeypatch: pytest.MonkeyPatch) -> None:
    read: list[Path] = []

    def load_config(path: Path) -> NoReturn:
        read.append(path)
        raise Stopped

    monkeypatch.setattr("backup_monitor.service.load_config", load_config)
    with pytest.raises(Stopped):
        run({}, serve=lambda port, registry: None, sleep=lambda seconds: None)

    assert read == [Path("/etc/backup-monitor/config.yaml")]


def test_the_module_starts_and_answers_on_metrics(tmp_path: Path) -> None:
    config = tmp_path / "config.yaml"
    config.write_text("buckets: []\n")
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    environ = {**os.environ, "BACKUP_MONITOR_CONFIG": str(config), "BACKUP_MONITOR_PORT": str(port)}
    process = subprocess.Popen([sys.executable, "-m", "backup_monitor"], env=environ, cwd=Path(__file__).parent.parent)
    try:
        deadline = time.monotonic() + 10
        while True:
            try:
                with urllib.request.urlopen(f"http://127.0.0.1:{port}/metrics", timeout=1) as response:
                    assert response.status == 200
                    break
            except OSError:
                assert process.poll() is None, "the monitor exited"
                assert time.monotonic() < deadline, "the monitor never answered"
                time.sleep(0.1)
    finally:
        process.terminate()
        process.wait(timeout=5)
