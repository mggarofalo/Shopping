## 1. Refactor

- [x] 1.1 Read legacy carted needs through `NeedLifecycle.activeNeeds` in `LegacyCartMigration`

## 2. Behaviour

- [x] 2.1 Insert copied needs with `NeedLifecycle.new` and a kind mapped from the catalog link when the stored kind is blank or unknown, with a test that copies blank-kind needs with a non-zero revision
