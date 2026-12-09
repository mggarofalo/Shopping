## Why

SHOPPING-390 (second half): after an account problem, `Try again` only reread the store. Once the launch check had run, it never asked iCloud again, so only reactivating the app or an account change could clear `Set up Shopping`.

## What Changes

- `Try again` asks iCloud for the account, then rereads the store. It is one check per tap; the Watch still does not poll.

Out of scope, and left for a product decision: opening the saved account's store at launch before iCloud answers (the first half of SHOPPING-390). The current requirement to wait protects against showing the previous account's cart to a new account; changing it needs the user's decision.

## Capabilities

### Modified Capabilities

- `watch-sync`: account checks on `Try again`.

## Impact

- ShoppingWatch only (`WatchShoppingService`, `PersistentWatchShoppingService`, `WatchPersistenceBootstrap`, `WatchShoppingSession`, `WatchShoppingView`). `ShopperSessionProvider` and the iPhone are unchanged.
- No Core Data model version, migration or CloudKit schema change.
