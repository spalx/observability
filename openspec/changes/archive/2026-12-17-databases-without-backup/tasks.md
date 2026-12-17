## 1. The monitor

- [x] 1.1 Test first: `expected` entries are read; one with no backup and no reason, with both, with a malformed
  database, a repeated one, an unknown setting or an ignored folder is refused
- [x] 1.2 Test first: the scan reports an expected backup as missing or there, only once every bucket has been listed,
  and every known database
- [x] 1.3 The configuration and the scanner

## 2. The alerts

- [x] 2.1 Test first: promtool cases for `BackupMissing` and `DatabaseWithoutBackup`
- [x] 2.2 The two rules

## 3. Docs and check

- [x] 3.1 `config.yaml.example` and the README explain `expected`
- [x] 3.2 Against a live server's data: the rule finds exactly the databases the list leaves out
