## Why

When a Watch Remove failed and the check read also failed, the row returned to groceries as if it were still saving: clock, `Saving your cart`, and `Saving cart…` on its card. A separate alert said the update could not be confirmed, so the row contradicted it (SHOPPING-393).

## What Changes

- An unconfirmed Remove's returned grocery row is marked unconfirmed: VoiceOver reads `Cart update not yet confirmed` and its card reads `Update unconfirmed`, as for an unconfirmed add or quantity change.
- A Remove whose grocery would not return to the list still shows no row.

No Core Data model, migration or CloudKit schema change. iPhone and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `watch-cart`: unconfirmed removes show as unconfirmed.
- `watch-app`: the card's unconfirmed state covers removals.
