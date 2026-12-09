## Why

One need record imported twice with the same occurrence ID made the grocery projection throw, and Groceries replaced every loaded row with `Couldn’t load groceries`. Only the owner's device repairs such duplicates, so a device-local or participant store could stay unusable (SHOPPING-349, docs/duplicate-need-incident.md).

## What Changes

- The grocery read leaves out needs whose occurrence ID is the all-zero UUID or is shared with another outstanding need, and returns every other row, its store counts and its shareable list.
- When a later Groceries read fails after rows were shown, the screen keeps the last rows and shows the stale list notice with the read's message instead of the full-screen failure. The failed state stays for a list that never loaded.
- Mutations and the other identity checks stay strict and still fail with `invalidOccurrenceIdentity`.

Out of scope: repairing or merging duplicates (SHOPPING-177), a conflict row for the hidden copies, and the In cart list's own failure handling.

No Core Data model version, migration or CloudKit schema change; older builds are unaffected. The Watch app and Siri actions do not use this read path and are unchanged.

## Capabilities

### Modified Capabilities

- `need-identity-safety`: an ambiguous need no longer blocks the list read.
- `grocery-list`: a failed read after rows were shown keeps them and shows the stale notice.
