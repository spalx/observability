import logging
import os
import time

from prometheus_client import CollectorRegistry, start_http_server

from backup_monitor.service import run


def _serve(port: int, registry: CollectorRegistry) -> None:
    start_http_server(port, registry=registry)


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    run(os.environ, serve=_serve, sleep=time.sleep)
