## Why

Grocery, catalog, Settings and recovery alerts show `error.localizedDescription`, but `NeedServiceError` and `PersistencePermissionError` do not conform to `LocalizedError`, so users read "The operation couldn’t be completed (Shopping.NeedServiceError error 14.)" (SHOPPING-354).

## What Changes

- Both error types describe themselves in plain language, once, at the source. Every alert that shows an error's description benefits without per-call-site edits.
- A refused write in a read-only home reads `You can’t change this home. Ask the owner for editing access.`
- The grocery and catalog editors keep their own draft-specific copy for the cases they already map.

Out of scope: rewording alert titles, and errors from other types (CloudKit, Core Data, cart services).

No Core Data model version, migration or CloudKit schema change. The error types are shared persistence code, so Watch failure notices that show one of these errors' descriptions get the same text; no Siri action shows them.

## Capabilities

### Modified Capabilities

- `grocery-needs`: errors from grocery and catalog commands carry readable text.
- `grocery-list`: the Undo failure alert shows that text instead of the system text.
