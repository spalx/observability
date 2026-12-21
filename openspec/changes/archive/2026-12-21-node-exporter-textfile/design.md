## Context

The agent's node-exporter and this server's own mount the host's root read-only at `/host`. This server layers its
own settings over the shared Prometheus service by repeating a shared command with changes.

## Decisions

**One fixed folder, `/var/lib/node_exporter/textfile`.** node-exporter's usual place on Linux, the same on every host,
so a script needs no setting to know where to write.

**This server repeats the shared node-exporter command with the flag**, as its overlay already does for Prometheus,
rather than changing the shared service, which every stack using it would then need the folder for.

**The folder is the host's to create.** node-exporter logs an error on every scrape while it is missing, so the README
says to create it before the agent starts. An empty folder adds nothing.

## Risks / Trade-offs

- [A host updates the agent before creating the folder] → node-exporter logs errors and reports
  `node_textfile_scrape_error 1`, while its other metrics go on; creating the folder clears it.
