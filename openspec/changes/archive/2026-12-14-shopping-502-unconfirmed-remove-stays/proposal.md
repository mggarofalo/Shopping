## Why

An unconfirmed Watch Remove shows the row as a grocery marked unconfirmed. When the item would not return to the list (for example a one-time need or one no longer listed), there was no grocery row to show, so the row disappeared from both lists although the entry may still be in the cart (SHOPPING-502).

## What Changes

- When a Remove is unconfirmed and the item would not return to the list, the row stays in the cart, marked unconfirmed (clock, `Cart update not yet confirmed`) with its controls disabled, until a read resolves it.
- A Remove that is still saving, not unconfirmed, still takes such a row off at once.

No Core Data model, migration or CloudKit schema change. iPhone and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `watch-cart`: unconfirmed removes keep a row with nowhere to return in the cart.
