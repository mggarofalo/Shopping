## Why

SHOPPING-364: when Buy anyway purchased nothing, the Watch always said `This item was already purchased. Choose Buy anyway to continue.`, even when the entry, its purchase rules or the need had changed. A retry reused the same row's operation, so checkout replayed the empty result until something else made the Watch reread.

## What Changes

- When Buy anyway purchases nothing, the Watch says the item was already purchased only when the entry now has a purchase the row did not acknowledge. Any other skip says `This cart entry changed. Review it and try again.`
- After a failed Buy anyway, the Watch rereads its store, so the next tap uses a fresh row and operation.

Out of scope: closing the item view after Buy anyway (SHOPPING-363), iPhone checkout.

## Capabilities

### Modified Capabilities

- `watch-cart`: Buy anyway failure messages and reread.

## Impact

- ShoppingWatch only (`PersistentWatchShoppingService`, `WatchShoppingSession`). The shared checkout service is unchanged.
- No Core Data model version, migration or CloudKit schema change.
