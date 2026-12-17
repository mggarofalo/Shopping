## Context

`ShoppingToastCenter.performAction` awaits a toast action's `perform` and dismisses the toast only when it returns true; while it runs, further taps on the same toast are ignored. Groceries uses this. Catalog (`CatalogView` / `CatalogActionsModel`), Categories (`CategoryMergeModel`) and the old In cart (`CartedGroceriesView` in `ChecklistViews.swift`) instead return true at once and start an unstructured `Task` for the restore.

## Decisions

- Each of the three actions awaits its restore inside `perform` and returns true once the restore returns, false when it throws. The restore still runs through `BlockingWriterWork`, off the main actor; only the awaiting moves. All code is in the Shopping (iPhone) target.
- A restore that returns without restoring (Catalog's `The grocery changed after removal…`, Clear carted's `Nothing restored…`, the category `Couldn’t undo. A newer category change was kept.`) closes the toast, as Groceries does for `Nothing restored…`: retrying cannot change the outcome.
- `CatalogActionsModel` folds its scope check and restore into one `undoRemoval(_:context:)` returning whether the toast closes plus the feedback to apply. `CategoryMergeModel.undo` becomes `async -> Bool` instead of returning a `Task`.

## Testing

ShoppingFast unit tests: `CatalogActionsModelTests` (restore closes the toast; a thrown restore keeps it and sets the alert; another household keeps it) and `CategoryMergeModelTests` (the category is restored by the time `perform` returns; a refused undo closes the toast). The old In cart path has no unit seam; `ChecklistUITests` covers its Undo.
