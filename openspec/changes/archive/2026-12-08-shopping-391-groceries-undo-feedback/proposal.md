## Why

Undo on the Groceries `Item removed` toast throws away how many groceries it restored (SHOPPING-391). When the removed grocery was changed or re-added since, the toast closes and nothing visibly happens. While the list is briefly unresolved, Undo says `Return to the household where you removed the item to undo it.` even though the user never left that home. Recently cleared and the legacy checkout already report both cases, with their own copy of the same notice.

## What Changes

- The restore notice (`Restored 1 item`, `Restored <n>; skipped <k> with newer changes.`, `Nothing restored. …`) moves into one place, `ClearRestoreNotice`, used by Recently cleared, the legacy checkout Undo and Groceries Undo.
- Groceries Undo shows that notice after the restore returns.
- Undo while the selected list is unresolved says `The list isn’t ready yet. Try Undo again in a moment.` and keeps the toast.

No model, migration or CloudKit change.

## Capabilities

### Modified Capabilities

- `grocery-list`: Groceries Undo reports what it restored, and the unresolved-list case has its own message.

## Impact

`Shopping/App/ClearRestoreNotice.swift` (new), `Shopping/Views/GroceriesView.swift`, `ChecklistViews.swift`, `RecentlyClearedView.swift`, `ShoppingTests/AppPresentationTests.swift`.
