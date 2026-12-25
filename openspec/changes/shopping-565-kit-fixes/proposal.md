## Why

An independent review of the ShoppingKit package (SHOPPING-555) found places where the package breaks a rule the specs already state, and places where the specs are silent and the package's answer is wrong. This change states the missing rules, so each fix has a scenario and a test.

The user's condition for accepting a lost change is that "the original state can be restored in the app (e.g. automatically undo a failed action)". Several of these rules protect exactly that.

## What Changes

- No Restore notice when an item I bought or removed was listed again, or when my edit was to a listing that has since been replaced by a new one. A purchase never raises a notice.
- Undo never changes a listing that someone made after the one my change touched, and never leaves a cart entry for an item that no longer exists or was taken off the list by the undo.
- A change that cannot be saved is undone, and the app shows the same state after a relaunch.
- Removing an item from the list also takes it out of carts that hold it after `Buy anyway`.
- After `Buy anyway` the entry is ordinary: if the item is bought again by someone else, the notice returns.
- `Check out (n)` counts only the items the checkout will take off the list.
- Deleting the selected store clears the store selection.
- A store named `Missing` does not take over items restricted to `Unknown store`.
- A one-time item bought 7 or more days ago is discarded when the app returns to the foreground, not only at launch.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `undo-and-restore`: no notice across a relisting, undo leaves newer listings alone, a failed save is undone.
- `cart-and-checkout`: the checkout count, `Buy anyway` entries become ordinary.
- `grocery-list`: removal empties every cart, including `Buy anyway` entries.
- `store-views`: deleting the selected store clears the selection.
- `import`: `Unknown store` cannot be captured by a store's name.
- `one-time-items`: discarding also happens while the app stays running.

## Impact

- `Packages/ShoppingKit` (ShoppingCore and ShoppingStore), `docs/design.md`, `docs/decisions.md`.
- The Home and the undo list move into one file, `home.json`. That is one persistent file fewer than the approved design, so the escalation rule does not apply. It is the orchestrator's choice, recorded in `docs/decisions.md`.
- Public API is added to, not renamed or removed. The view workers and the Watch read the same rules from ShoppingCore.
- Out of scope: the notices surface and member names on a notice (M2), views, CloudKit.
