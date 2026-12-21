## 1. Per-product trace caps

- [x] 1.1 `scripts/generate.sh` reads `TRACE_CAPS_GIB`, refuses an unknown product or a size outside 1–1000, and writes
      each product's trace group with its cap; 10 GiB when unnamed
- [x] 1.2 `env/.env.example` and the README explain `TRACE_CAPS_GIB`
- [x] 1.3 Check: generate with no caps (unchanged output), with `alpha=40`, and with an unknown product and a bad size
      (both refused)

## 2. OpenSearch heap

- [x] 2.1 `infra/docker/opensearch/compose.yml` gives OpenSearch a 2 GB heap and a 4 GB limit; the README says so
- [x] 2.2 Check: `docker compose config` shows the merged heap and limit

## 3. Deploy

- [ ] 3.1 On the server: set the cap, recreate OpenSearch and housekeeping, and check the heap, the retention groups
      and that every product's writes continue
