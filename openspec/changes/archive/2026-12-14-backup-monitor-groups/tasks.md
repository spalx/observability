## 1. Groups

- [x] 1.1 Test first: folders under a group pattern fold into one backup named after the shortest matching folder,
      with the newest object across them, no previous size, the group's allowed age and its product; ignore still
      applies; a folder outside every group is unchanged
- [x] 1.2 `groups` in the configuration and the grouping in the folder summary; an unknown setting is still refused

## 2. Docs and check

- [x] 2.1 `config.yaml.example` and the README explain `groups`
- [x] 2.2 Test: a scan of a bucket with month folders reports one backup per group, and a promtool test shows a
      group with no previous size never fires `BackupShrank`
