## 1. Fix

- [x] 1.1 `CategoryFillContent` separates loading, failed, empty and candidates; the failed state shows `Try Again`
- [x] 1.2 Test: a failed read maps to the failed state whatever candidates were loaded before

## 2. Checks

- [x] 2.1 `CategoryIntelligenceTests`, `openspec validate shopping-482-category-fill-load-failed --strict`
