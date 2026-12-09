## Why

When an old cart entry was already decided elsewhere, `Old cart entries` showed errors that describe something else (SHOPPING-422): claiming an entry another account had claimed said `Your account changed. Reopen your cart after account setup.`, and discarding an entry already claimed (for example on another device) said `This action identifier was already used for a different action.`

## What Changes

- An entry claimed by another account fails with `Another shopper already claimed this entry.`, for a claim or a discard.
- A discard of an entry already claimed fails with `This entry was already claimed.`; a claim of an entry already discarded fails with `This entry's old cart status was already discarded.`
- After a failed decision the screen reloads its pending entries, so an entry decided elsewhere leaves the list.

Out of scope: which decision wins (a claim still wins across devices). No Core Data model version, migration or CloudKit schema change. iPhone only.

## Capabilities

### Modified Capabilities

- `legacy-cart`: decision conflict messages and the reload after a failed decision.

## Impact

`PersonalCartModels.swift` (`PersonalCartError`), `LegacyCartMigration.swift`, `LegacyCartReviewView.swift`, `PersonalCartServiceTests.swift`.
