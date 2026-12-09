## Why

Legacy Clear carted always saves a clear operation, even when every captured grocery changed and nothing was cleared, so `Recently cleared` lists a `Restore cleared groceries` entry that restores nothing. The operation also keeps every captured grocery, so restoring a Clear carted that cleared 2 of 3 reads `Restored 2; skipped 1 with newer changes.` although nothing was skipped, while the checkout toast's Undo, which counts only cleared groceries, reports the same restore as complete (SHOPPING-469).

## What Changes

- Clear carted records its operation only when it cleared at least one grocery, and the recorded operation holds only the groceries it cleared, with their captured revisions.
- Restoring from `Recently cleared` therefore counts against the cleared groceries, matching the toast's Undo.
- A Clear carted that cleared nothing shows its toast without `Undo`.
- Confirming the same capture again still clears nothing more; a different capture reusing the operation ID still fails with the scope-changed error.

Out of scope: operations already saved by earlier builds keep their full capture and their old counts; row `Remove` operations, which always clear their one grocery.

No Core Data model version, migration or CloudKit schema change: the operation's snapshot keeps the same `ClearCartedToken` encoding, narrowed to fewer groceries, which older builds read unchanged. iPhone only; legacy Clear carted is not on the Watch or in Siri actions.

## Capabilities

### Modified Capabilities

- `legacy-cart`: Clear carted records only what it cleared, and an empty clear offers no Undo.
- `grocery-list`: Recently cleared restore counts skipped groceries against what the operation cleared.

## Impact

`Shopping/Persistence/NeedService.swift` (`clearCarted(using:)`), `Shopping/Views/ChecklistViews.swift`, and their tests.
