## Why

When a home deletion was refused before anything was recorded (the home changed after the confirmation was prepared, or sharing was still finishing), the confirmation flow could not find a recorded status and invented a retained one. Home details then showed `Deletion needs attention.` with `Check Deletion`, which re-ran the refused deletion and kept failing, and `Delete Home` stayed disabled until the details were reopened. The local Home Settings showed `Couldn’t confirm deletion. Check status.` for a deletion that never started. (SHOPPING-382)

## What Changes

- Checking a deletion that was never recorded reports that explicitly instead of a general "home changed" error.
- When confirmation fails and the check proves nothing was recorded, the refusal is shown with its reason, no deletion status or `Check Deletion` appears, and `Delete Home` stays enabled so the user can prepare a new confirmation.
- When the check cannot tell (for example it fails to read), the current safe behaviour stays: the deletion is treated as retained and only `Check Deletion` is offered.

Out of scope: the deletion service's own validation and the uncertain-outcome path for recorded deletions.

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `home-lifecycle`: a refused, unrecorded deletion leaves `Delete Home` available.
- `device-local-home`: the local Home Settings show the refusal reason instead of `Couldn’t confirm deletion. Check status.`

## Impact

`HomeDeletionError`, `HomeDeletionService.reconcile`, `HomeDeletionFlow`, `HomeDetailsModel`, `LocalHomeSettingsModel`.
