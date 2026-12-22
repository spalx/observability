## 1. Thirty days

- [x] 1.1 Update the shared OpenSearch service. Verify it is identical to its source
- [x] 1.2 Test first: `scripts/test/generate.test.sh`. Verify it fails before the change
  Done 2026-12-22: 7 of its 10 checks failed (the age, the log caps and what is refused); all pass after
- [x] 1.3 `scripts/generate.sh`: 30 days and `LOG_CAPS_GIB`, both caps read by one function; `env/.env.example`, README
