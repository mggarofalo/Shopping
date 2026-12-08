## 1. Spoken failures

- [x] 1.1 `ShoppingActionError` gains `readOnly`, `storeUnavailable` and `missingName`; one mapping turns store errors into these (`ShoppingActionError(storeFailure:)`), used by `CatalogActionContext` store work and by readiness for a failed store. Tests: denied write → `readOnly`; account change → `scopeChanged`; failed store → `storeUnavailable`; other errors → `unavailable`
- [x] 1.2 Blank names: `Add item` asks for a blank name; `CatalogAddDialogue` fails a blank name with `missingName`. Test: whitespace-only name throws `missingName`
