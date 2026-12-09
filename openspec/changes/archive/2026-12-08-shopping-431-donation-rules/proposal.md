## Why

Two in-app saves are donated to iOS as grocery adds when they should not be (SHOPPING-431):

- `Need again` on a suggestion in the new grocery editor is donated even when it only moves the grocery out of the cart. The editor reports every save the same way, so Groceries counts the cart move as an add. Cart moves from Groceries are already not donated.
- A new one-time grocery saved in the editor is donated, so its name can come back as an iOS suggestion, against the rule that one-time needs never seed suggestions.

The user decided the one-time question on 2026-12-07 (p48 decisions, SHOPPING-431): asked "should one-time item names ever be donated to iOS?", they picked "Never donate one-time": only remembered catalog items are donated.

## What Changes

- The grocery editor tells Groceries what a save did: added a catalog item, added a one-time grocery, edited a grocery, or moved one out of the cart.
- Only a save that added a catalog item is donated. A one-time add and a cart move, including `Need again` on a suggestion that was in the cart, are not.

Out of scope: when a donation runs, what it carries, the Catalog tab and category-suggestion donation paths (they add only catalog items), and the legacy-cart `Need again` path on Groceries.

No Core Data model version, migration or CloudKit schema change. iPhone app only; Siri actions and the Watch app are unchanged.

## Capabilities

### Modified Capabilities

- `add-donations`: cart moves and one-time groceries are never donated.

## Impact

`Shopping/Views/NavigationModels.swift`, `Shopping/Views/GroceryEditorView.swift`, `Shopping/Views/GroceriesView.swift`, `ShoppingTests/GroceryAddDonorTests.swift`, `docs/design/system-actions.md`.
