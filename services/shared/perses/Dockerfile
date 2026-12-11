# The Perses image has no shell or HTTP client, so its healthcheck runs this static busybox.
FROM busybox:1.38.0-musl AS busybox

FROM persesdev/perses:v0.55.1
COPY --from=busybox /bin/busybox /busybox
COPY config.yaml /etc/perses/config.yaml
COPY provisioning /etc/perses/provisioning
