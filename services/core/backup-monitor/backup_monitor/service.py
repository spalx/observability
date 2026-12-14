import logging
from collections.abc import Callable, Mapping
from pathlib import Path

from prometheus_client import CollectorRegistry

from backup_monitor.config import load_config
from backup_monitor.scanner import Scanner

log = logging.getLogger("backup_monitor")


def run(
    environ: Mapping[str, str],
    serve: Callable[[int, CollectorRegistry], object],
    sleep: Callable[[float], None],
) -> None:
    config = load_config(Path(environ.get("BACKUP_MONITOR_CONFIG", "/etc/backup-monitor/config.yaml")))
    scanner = Scanner(config, environ=environ)
    registry = CollectorRegistry()
    registry.register(scanner)
    port = int(environ.get("BACKUP_MONITOR_PORT", "9340"))
    serve(port, registry)
    log.info(
        "Watching %d bucket(s), scanning every %s, metrics on :%d", len(config.buckets), config.scan_interval, port
    )
    while True:
        scanner.scan()
        sleep(config.scan_interval.total_seconds())
