## Why

The same action buzzed on one screen and not another (SHOPPING-427): a personal checkout, removing a My cart entry, creating a store from an editor's `Add store` sheet and the grocery editor's `Remove item` played no haptic, while a legacy Clear carted, a Groceries uncart, a Settings store save and a row's `Remove` do.

## What Changes

- A confirmed personal checkout that purchased at least one entry plays a success haptic, like Clear carted.
- Removing an entry from My cart (swipe or VoiceOver action) or from the `Cart item` sheet plays a light haptic once saved, like removing from the cart on Groceries.
- The editor's `Add store` sheet plays a success haptic when it creates a store or restores an archived one, like a Settings store save; choosing an active store plays none.
- The grocery editor's `Remove item` plays a warning haptic, like a row's `Remove`.

Out of scope: the editor's `Add category` sheet, which still plays none, and the Watch. No haptic test harness exists and these calls sit in view tasks, so no automated test proves them; the haptic event values are unchanged. No Core Data model version, migration or CloudKit schema change.

## Capabilities

### Modified Capabilities

- `app-shell`: My cart and saved carts are no longer silent.
- `metadata-management`: the editor's `Add store` sheet haptic.
- `grocery-item-editor`: `Remove item` haptic.
- `personal-cart`: My cart removal haptic.
- `personal-checkout`: checkout haptic.

## Impact

`PersonalCheckoutView.swift`, `PersonalCartView.swift`, `PersonalCartItemView.swift`, `StoreCreationView.swift`, `GroceryEditorView.swift`.
