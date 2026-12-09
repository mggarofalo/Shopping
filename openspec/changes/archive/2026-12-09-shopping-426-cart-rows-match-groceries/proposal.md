## Why

My cart rows showed only the title, quantity and notes, sorted by title, so urgent and assigned items could not be told apart and the `Only buy here` / `Can buy here` symbol was missing (SHOPPING-426). The user chose "Match Groceries rows": the same row content and ordering in both lists.

## What Changes

- A My cart row shows what the grocery's Groceries row shows: the name with the assigned person, the urgent symbol, the purchase-rule summary with the selected-store symbol, `One-time`, notes and other shoppers' cart presence, with the cart's own `N×`. The row's accessibility value matches Groceries'.
- Within a category, My cart lists Urgent entries first, then by name, like Groceries.
- When the grocery is no longer in the home (a saved cart of a deleted home, a cleared grocery), the row falls back to the entry's saved name, urgency, notes and purchase rules, without a person or store symbol.
- The selected-store symbol follows the Groceries store selection; a saved cart has none.
- Refactor first: Groceries' row content moves into `GroceryRowDetails` and `GroceryRowSupportingDetails`, used by both lists; `GroceryRowContext.model(forCartEntry:need:otherCartCount:storeNames:)` builds a My cart row model.

Out of scope: row actions (tap still opens `Cart item`, swipe still removes). No Core Data model version, migration or CloudKit schema change. iPhone only; the Watch is unchanged.

## Capabilities

### Modified Capabilities

- `personal-cart`: My cart row content and order.

## Impact

`GroceryNeedRow.swift`, `GroceryRowModel.swift`, `PersonalCartView.swift`, `PersonalCartServiceTests.swift`.
