# The Collector image has no shell or HTTP client, so its healthcheck runs this static busybox. Same image as the
# server's own Collector.
FROM busybox:1.38.0-musl AS busybox
# The disk queue's directory, owned by the Collector's user, so the named volume mounted there starts writable.
RUN mkdir -p /queue

FROM otel/opentelemetry-collector-contrib:0.166.0
COPY --from=busybox /bin/busybox /busybox
COPY --from=busybox --chown=10001:10001 /queue /var/lib/otelcol/queue
COPY config.yaml ssh-logins.yaml /etc/otelcol-contrib/
