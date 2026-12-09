## Why

`CatalogErrorCopy` was written for the catalog editor, which keeps a draft, but Catalog's list actions (load, Remove from list, archive, delete, batch actions, Add to list) and Add to Groceries used it too. A stale Remove from list, a refused delete or a load failure therefore said `Review your draft and try again.` or `Your draft has been kept.` when there was no draft (SHOPPING-406).

## What Changes

- Catalog list actions and Add to Groceries use action copy without a draft: `The household or selected details changed. Try again.`, `This catalog item is no longer available.` and `Some shared items have conflicting identities.` Other messages are unchanged.
- The catalog editor keeps its draft wording.

## Capabilities

### Modified Capabilities

- `catalog`: load, Remove from list and stale delete errors no longer mention a draft.
- `add-to-groceries`: a changed item no longer mentions a draft.

## Impact

`Shopping/Views/CatalogEditorView.swift` (`CatalogErrorCopy.actionMessage`), `CatalogView.swift`, `GroceryCatalogAddView.swift`, `ShoppingTests/AppPresentationTests.swift`. No model or sync change.
