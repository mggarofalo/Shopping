## Context

`ShoppingToastCenter` (Shopping target, main actor) schedules one dismissal task per toast when it is shown. `performAction` runs the toast's action and dismisses the toast only when the action returns true, but never touches that task.

## Decisions

- `performAction` cancels the toast's dismissal task once it accepts the tap (the existing `performingToastIDs` guard still drops a second tap). When the action returns false and the toast is still shown, it schedules a fresh window of the toast's own delay (10 seconds for an action toast). A toast therefore never stays forever: either the action closes it, the shopper dismisses it, or the new window ends it. An action that never returns would keep the toast; every action here awaits a bounded writer call.
- Catalog's `undoRemoval` returns `closesToast: false` for a missing service or a retired screen, as `CategoryMergeModel.undo` already does. A home switch removes toasts anyway, so this only matters if the toast outlives its screen.
- In cart's quantity sheet reads the grocery from `allScopedCartedNeeds`, the same set the screen's commands use, rather than `visibleCartedNeeds`.

## Tests

- ShoppingFast: `AppPresentationTests` drives `performAction` with a controllable sleeper (timer stopped while the action runs; a fresh window after it returns false). `CatalogActionsModelTests` covers the Catalog `Undo` that cannot run. `CategoryMergeModelTests` covers a restore that throws something other than a newer change.
- ShoppingFull UI: `CategoryManagementUITests.testDeletingAnInUseStoreAsksToArchiveIt` deletes an in-use store and checks the `Archive <name>?` alert and its `Archive store` button, with no `Delete store`.
