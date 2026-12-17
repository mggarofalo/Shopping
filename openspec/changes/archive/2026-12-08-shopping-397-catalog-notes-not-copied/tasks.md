## 1. Fix

- [x] 1.1 Stop copying item notes into a new remembered need in `applyCatalogAdd` and `applyCatalogSuggestion`
- [x] 1.2 Tests: a catalog add and a catalog suggestion of an item with notes create a need with empty notes and leave the item's notes unchanged

## 2. Checks

- [x] 2.1 Targeted tests and `openspec validate shopping-397-catalog-notes-not-copied --strict`
