## Why

SHOPPING-389: store counts in `Stores` skipped the check that the home accepts this shopper's changes, which the groceries list applies. In a read-only, lost or unauthorized home the chooser showed non-zero counts while each store's list read `Nothing to get here`, with no reason.

## What Changes

- Store counts and the groceries list use one rule: a need counts only while the home accepts this shopper's changes, so a read-only home shows zero counts.
- When the home does not accept changes, the empty groceries list reads `Household changes are unavailable. Your personal cart and purchases are saved.` instead of `Nothing to get here`.

Out of scope: the cart screen and checkout, which already handle read-only homes; home selection (SHOPPING-351).

## Capabilities

### Modified Capabilities

- `watch-app`: store counts and the empty groceries list in a home that does not accept changes.

## Impact

- ShoppingWatch only (`PersistentWatchShoppingService`, `WatchShoppingSnapshot`, `WatchShoppingView`). No iPhone or Siri change.
- No Core Data model version, migration or CloudKit schema change.
