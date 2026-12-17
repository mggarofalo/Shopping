## 1. Fix

- [x] 1.1 `IntelligentCategoryPicker.resultIsCurrent` checks the pending request and the draft; the success and error paths both use it
- [x] 1.2 Test: a result is current only for the same pending request, name and selection

## 2. Checks

- [x] 2.1 `CategoryIntelligenceTests`, `openspec validate shopping-409-stale-classifier-error --strict`
