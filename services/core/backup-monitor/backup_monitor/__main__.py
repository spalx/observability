"""Scans the configured buckets on a timer and serves the results on /metrics."""

import logging
import os
import time
from pathlib import Path

from prometheus_client import CollectorRegistry, start_http_server

from backup_monitor.config import load_config
from backup_monitor.scanner import Scanner

log = logging.getLogger("backup_monitor")


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    config = load_config(Path(os.environ.get("BACKUP_MONITOR_CONFIG", "/etc/backup-monitor/config.yaml")))
    scanner = Scanner(config)
    registry = CollectorRegistry()
    registry.register(scanner)
    port = int(os.environ.get("BACKUP_MONITOR_PORT", "9340"))
    start_http_server(port, registry=registry)
    log.info(
        "Watching %d bucket(s), scanning every %s, metrics on :%d", len(config.buckets), config.scan_interval, port
    )
    while True:
        scanner.scan()
        time.sleep(config.scan_interval.total_seconds())


if __name__ == "__main__":
    main()
