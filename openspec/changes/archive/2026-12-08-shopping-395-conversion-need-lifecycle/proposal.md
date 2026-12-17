## Why

`Use iCloud` copies the local home's groceries by inserting `Need` rows directly. It copied the stored kind unchecked and kept the source revision instead of starting each copy as a new need, so a blank kind from old data reached the new iCloud home, where some screens treat it as remembered and others do not. `LegacyCartMigration` also repeated the active-need predicate by hand (SHOPPING-395).

## What Changes

- Each copied grocery starts as a new active need (`NeedLifecycle.new`, revision 0).
- A copied grocery whose stored kind is blank or unknown is saved as remembered when it names a catalog item, and as one-time otherwise.
- `LegacyCartMigration` reads active needs through `NeedLifecycle.activeNeeds` (no behaviour change).

No model, migration or CloudKit schema change. The Watch and Siri are unaffected.

## Capabilities

### Modified Capabilities

- `device-local-home`: copied groceries start as new needs with a valid kind.
