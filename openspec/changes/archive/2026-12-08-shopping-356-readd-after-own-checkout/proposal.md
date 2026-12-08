## Why

While the shopper's own checkout is held (their access to a shared Home is not yet verified, for example offline or on a fresh background launch), the grocery leaves their own list at once but stays active for the household. Adding the item again then follows the household's view: Siri's `Add item` says `<name> is already on your grocery list.`, `Add grocery by voice` says `Your Home or account changed. Please start the action again.`, Catalog says `Already on the grocery list`, and `Add to Groceries` focuses a grocery the shopper cannot see. The shopper asked for the item and nothing reappears (SHOPPING-356).

## What Changes

- Re-adding an item whose grocery only the shopper's own held checkout hides renews that same grocery, as `addRememberedNeed` already does (docs/watchos-companion.md, SHOPPING-273): it records new demand, so the grocery returns to the shopper's list and the later receipt does not fulfil it. One grocery, never two.
- This applies to every catalog add: Siri `Add item` and `Add grocery by voice` (reply `Added <name> to your grocery list.`), Catalog `Add to list`, and the suggestions in `Add to Groceries`.
- A grocery the shopper can still see is reported as already on the list, as before.

Out of scope: the household rule for replacement lineage and publication (unchanged); checkouts that may still be published (they already create a replacement grocery); donation rules (SHOPPING-431).

No Core Data model version, migration or CloudKit schema change; the renewal writes the same fields an edit does, which older builds read unchanged. Affects the iPhone app and Siri actions; the Watch adds through the same `NeedService` paths and is not changed separately.

## Capabilities

### Modified Capabilities

- `personal-checkout`: re-adding while the own checkout is held renews the grocery instead of writing nothing.
- `siri-actions`: the already-on-list check follows the shopper's own view.

## Impact

`Shopping/Persistence/NeedService.swift` (`captureCatalogAdd`, `applyCatalogAdd`, `applyCatalogSuggestion`) and `ShoppingTests/ParticipantOwnCheckoutTests.swift`.
