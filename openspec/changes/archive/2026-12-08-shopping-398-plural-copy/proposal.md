## Why

Checkout, undo and batch review copy put a count into fixed plural text, so a count of one reads `1 items`, `Kept 1 changed items.`, `Restored 1 items` and `2 will be retained because it is` (SHOPPING-398).

## What Changes

- One count helper gives `1 item` / `N items`; the personal `Check out` sheet, its result toast, the undo toast and the legacy Clear carted toast use it.
- The batch review says `1 will be retained because it is …` for one and `N will be retained because they are …` otherwise.

Out of scope: other copy, localisation and String Catalog adoption. No Core Data model version, migration or CloudKit schema change. iPhone app only; the Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `personal-checkout`: singular sheet count and result toast.
- `purchase-history`: singular undo toast.
- `legacy-cart`: singular Clear carted toast.
- `metadata-management`: batch review agrees with its count.

## Impact

`Shopping/Views/CountCopy.swift` (new), `PersonalCheckoutView.swift`, `PersonalPurchaseHistoryView.swift`, `ChecklistViews.swift`, `ShoppingListStyle.swift`, and a unit test.
