## Why

An independent review of the assembled app (SHOPPING-566) found places where it misleads someone shopping with it: an add that vanishes without a word, a cart narrowed by filters it does not show, a new item that cannot be given a category from the list, rows that break by letter at large text sizes, and an Undo button that does not say what it will undo. The user asked to "keep building until we have an app I can actually use for shopping list management".

## What Changes

- An add whose row the selected store hides, or that is already on the list or in my cart, says so in one line in the add bar. No alert and no sheet.
- The category and store controls of the add bar show once something is typed, so more of the list stays visible.
- The editor of a listed item also sets the item's category and stores, for catalog and one-time items alike. One Undo reverses the whole edit.
- A one-time row is marked. Rows stay readable at accessibility text sizes.
- In my cart shows the store picker and filters that narrow it, and its nothing-matches state offers the same reset as the list's.
- `Check out` is hidden when it would take nothing off the list.
- Undo shows what it will undo. Stepping a quantity several times in a row in my cart is one undo step.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `grocery-list`: add feedback, when the add options show, editing category and stores from the list, row marks and large text.
- `cart-and-checkout`: the cart shows its filters with a reset; `Check out` is hidden at 0.
- `one-time-items`: a one-time item's category and stores can be changed after it is added.
- `undo-and-restore`: Undo names the change; one undo step for an editor save and for a run of quantity steps.

## Impact

- `Packages/ShoppingKit`: one new command that edits an item and its listing together, and a way to fold a change into the previous undo step.
- `App/Groceries`, `App/Cart`, `App/Catalog`, `App/Shared`, `App/RootView.swift`.
