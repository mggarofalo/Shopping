## Why

After a successful Buy anyway, neither device closes the item view. On iPhone the `Cart item` sheet keeps showing the captured entry with `Already purchased` and `Buy anyway`, and a second tap fails with `This cart entry changed. Review it and try again.` On the Watch the card switches to `This item has changed. Return to the list to see the latest groceries.`, which reads like a failure (SHOPPING-363).

## What Changes

- iPhone: when the `Check out` sheet opened from `Buy anyway` confirms successfully, the `Cart item` sheet closes with it. Cancelling or a failed confirmation leaves it open.
- Watch: a successful `Buy anyway` closes the item card and returns to the list. A refused Buy anyway keeps the card open with its notice.

Out of scope: checkout and Buy anyway rules, the result toast, and other Watch card actions.

No Core Data model version, migration or CloudKit schema change. Affects the iPhone app and the Watch app; Siri actions have no Buy anyway.

## Capabilities

### Modified Capabilities

- `personal-checkout`: Buy anyway from the Cart item sheet closes the sheet after a confirmed checkout.
- `watch-cart`: Buy anyway closes the item card on success.

## Impact

`Shopping/Views/PersonalCartItemView.swift`, `Shopping/Views/PersonalCheckoutView.swift`, `ShoppingWatch/WatchItemCard.swift`, and the Buy anyway UI test.
