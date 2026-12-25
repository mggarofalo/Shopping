## Why

Building the ShoppingKit package (SHOPPING-555) meant choosing an answer wherever the specs were silent about something a shopper can see. This change writes those answers down as requirements, so the view workers and the tests share one rule instead of each guessing.

## What Changes

- The `Uncategorized` section comes last, and rows within a category are in name order after Urgent.
- Add-field matches list names that start with the typed text first, and stop at 8.
- Removing an item from the list also takes it out of every cart, so nobody is told it was `Already purchased`.
- Removing a one-time item from the list discards it; undo brings it back.
- Category and people names are unique ignoring case, as store names already are, and no category can be named `Uncategorized`.
- `Buy anyway` on an item that is off the list keeps it in my cart, and my checkout then only empties the cart.
- An export that names a store, category or person it does not contain, repeats a catalog name, or holds a quantity outside 1 to 99 is refused whole.
- An item the old app held as restricted with no store arrives restricted to `Unknown store`.
- One-time items on the old list arrive as one-time items. An import clears undo.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `grocery-list`: section and row order, match order, removal empties carts.
- `one-time-items`: removal from the list discards the item.
- `household-settings`: unique category and people names.
- `cart-and-checkout`: `Buy anyway` while the item is off the list.
- `import`: refused exports, restrictions with no store, one-time items, undo after import.

## Impact

- `Packages/ShoppingKit` (ShoppingCore, ShoppingStore, ShoppingFixtures) and `docs/import-format.md`.
- The iPhone app and the Watch app both read these rules from ShoppingCore. The shortcuts are not affected.
- Out of scope: views, CloudKit, sharing, and the old app's export build.
- Escalation rule: nothing is added beyond what the orchestrator's brief for SHOPPING-555 lists (the package, the Home file and the undo file from the approved design, and one UserDefaults value for the selected store).
