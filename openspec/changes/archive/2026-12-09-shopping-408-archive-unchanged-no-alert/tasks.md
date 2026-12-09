## 1. Fix

- [x] 1.1 `Archive item` and `Restore item` apply at once when the form matches the saved item, and confirm otherwise
- [x] 1.2 UI test: archiving an unchanged item closes the editor without an alert (the edited-form alert stays covered by the dirty-restore test, which takes the same branch)

## 2. Checks

- [x] 2.1 Build, the Catalog archive UI tests, `openspec validate shopping-408-archive-unchanged-no-alert --strict`
