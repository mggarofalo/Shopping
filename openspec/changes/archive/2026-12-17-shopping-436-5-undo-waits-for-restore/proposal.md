## Why

In Catalog, Categories and the device-local In cart, tapping `Undo` closes its toast at once and runs the restore afterwards. If the restore throws, the shopper sees an error but the toast and its `Undo` are gone, so the undo cannot be tried again. Groceries already keeps its `Item removed` toast until the restore returns (grocery-list, "Undo failure keeps the toast"). The user chose the same rule for the other three screens (Phase 49 decision D4, SHOPPING-436).

## What Changes

- Catalog `Remove from list`, the Categories delete or merge, and Clear carted keep their `Undo` toast until the restore returns, and ignore further taps on it meanwhile (app-shell already ignores a second tap on a running action).
- The toast closes when the restore returns, including when it restored nothing or a category undo was refused because a newer change was kept.
- If the restore throws, the screen's existing alert shows the error and the toast stays, so `Undo` can be tried again.
- Out of scope: Groceries (already waits), Recently cleared, the wording of any message, and when `Undo` is refused for another home (unchanged: the toast stays and nothing is restored).

No Core Data model version, migration or CloudKit schema change; older builds read the data unchanged. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `catalog`: `Undo` after `Remove from list` waits for the restore; a thrown restore keeps the toast.
- `household-metadata`: the category delete or merge `Undo` waits for the restore; a thrown restore keeps the toast.
- `legacy-cart`: the Clear carted `Undo` waits for the restore; a thrown restore keeps the toast.
