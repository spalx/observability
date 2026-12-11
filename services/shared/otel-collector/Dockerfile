# The Collector image has no shell or HTTP client, so its healthcheck runs this static busybox.
FROM busybox:1.38.0-musl AS busybox

FROM otel/opentelemetry-collector-contrib:0.166.0
COPY --from=busybox /bin/busybox /busybox
COPY config.yaml /etc/otelcol-contrib/config.yaml
COPY stack.yaml /etc/otelcol-contrib/stack.yaml
CMD ["--config=/etc/otelcol-contrib/config.yaml", "--config=/etc/otelcol-contrib/stack.yaml"]
