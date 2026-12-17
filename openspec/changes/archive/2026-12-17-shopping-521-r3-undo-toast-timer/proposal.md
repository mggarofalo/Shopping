## Why

Phase 49 decision D4 (SHOPPING-436) was "The toast stays until the restore succeeds; a failure can be retried." A fourth review of the Phase 49 behaviour commits (SHOPPING-521) found that the app-wide toast timer keeps running while an `Undo` runs: a toast tapped near the end of its 10 seconds disappears mid-restore, and a restore that throws late leaves little or no time to retry. The same review found smaller gaps: Catalog closes its toast when it cannot run an `Undo` at all, app-shell's "refused action" sentence contradicts the category refusal that closes its toast, the three "failure keeps the toast" scenarios promise an alert that only an open screen can show, and In cart's quantity sheet looks its grocery up among the filtered rows, so a filter or a failed read says `This item changed` when it did not.

## What Changes

- app-shell: while a toast's action runs, its dismissal timer stops. When the action returns without closing the toast, a fresh 10-second window starts, so the toast can be retried and still always ends. This applies to every `Undo` toast, Groceries included.
- app-shell: the toast stays after an action only when the action cannot run for the current home; screens may close it after other refusals (as Categories does for a newer change).
- catalog: an `Undo` Catalog can no longer run (no service, or the screen was replaced) leaves the toast.
- catalog, household-metadata, legacy-cart: the error alert after a thrown restore is shown while the screen is open; the toast stays either way.
- grocery-list: In cart's quantity sheet judges a change against the grocery among all carted groceries of the list, not only the rows the filters show.
- Out of scope: showing the error when the screen is gone (recorded as a finding), In cart sheets being replaced by Groceries' queue (F8), and any copy change.

No Core Data model version, migration or CloudKit schema change; older builds read the data unchanged. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `app-shell`: an action toast's timer pauses while its action runs and restarts after a failed action; the refusal rule is narrowed to the wrong home.
- `catalog`: an `Undo` that cannot run leaves the toast; the alert is limited to an open screen.
- `household-metadata`: the alert after a thrown restore is limited to an open screen.
- `legacy-cart`: the alert after a thrown restore is limited to an open screen.
- `grocery-list`: In cart's quantity sheet ignores filters when checking for a change.
