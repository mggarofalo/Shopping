## Why

The user used the rewritten app from TestFlight for the first time and said: "list/cart should be icons. undo doesn't need to be visible without an option (and should be an icon if visible, not text). we don't need urgency. [...] once I added something and deleted it, I have an undo option visible everywhere which is bad UX. not clear to me that I need undo at all tbh." (SHOPPING-568)

## What Changes

- The switch between the list and In my cart shows two icons. VoiceOver still hears `List` and `In my cart`.
- **BREAKING** The Undo button leaves every navigation bar. One Undo icon is left: in In my cart, right after a checkout, until the next change or until the shopper leaves In my cart. Checkout takes many items off the list in one tap with no confirmation, which is why it keeps one (the orchestrator's choice, not the user's).
- **BREAKING** Urgency is removed: the row marking, the editor's toggle, the swipe action, the Urgent filter and the Urgent-first order. A Home saved with it still opens, and an export file that carries it still imports; the marking is dropped.
- Explanatory text goes: the lines under empty-state titles, the footers in Settings and on the item forms, and a header that repeated its field. The user: "by eyebrows, I mean the subheadings with AI slop. also the little hint text bits". The store section of an item form is headed by its rule (`Any store`, `Only buy here`, `Can buy here`) in place of the sentence under it. No requirement quoted the removed text.
- The app still keeps the before-values of recent changes on the device. The notice with Restore and the rollback of a change that could not be saved depend on them, and the user's condition for a lost change stands: "as long as the original state can be restored in the app (e.g. automatically undo a failed action)".

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app-navigation`: the list and cart switch shows icons.
- `undo-and-restore`: Undo is offered only for a checkout, right after it; the requirements about undoing other changes go.
- `grocery-list`: no Urgent marking, order, toggle or filter.
- `cart-and-checkout`: the filter scenario uses the category filter; the trace of a checkout is the Undo offered right after it.
- `store-views`: filters are search and category.
- `import`: urgency is not imported, and a file that has it still imports; the requirement about Undo after an import goes.
- `catalog`: deleting an item is confirmed and not undoable.
- `one-time-items`: removing a one-time item is not undoable.
- `watch`: no Urgent marking or order. Its Undo requirement is left as it is for the Watch milestone to settle.

## Impact

- `App/RootView.swift`, `App/Shared` (`UndoButton.swift` is deleted, `ItemRow`), `App/Groceries`, `App/Cart`, `App/Catalog`, `App/Settings`, the UI tests.
- `Packages/ShoppingKit`: `Listing.urgent`, `ListingEdit.urgent`, `Row.urgent`, `Filter.urgentOnly` and `ExportListing.urgent` are removed. The undo list, `HomeState.undo()` and `undoTitle` are unchanged.
- The Watch app is not built yet; only its spec changes. The shortcuts are not affected.
- Adds nothing the escalation rule names.

## Out of scope

- "I don't have a way to import from the old app": the old app's export release, handled separately.
- Removing the undo list itself.
