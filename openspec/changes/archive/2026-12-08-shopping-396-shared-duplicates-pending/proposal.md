## Why

Reconciliation of identical need copies only ever runs on the owner's private iCloud store; shared stores and the device-local store never delete copies. But while a participant's shared store held duplicate need IDs, the reconciler still reported reconciliation as pending, so every successful CloudKit import or export fetched every Need in that store again and reran a history pass, for the rest of the session (SHOPPING-396).

## What Changes

- A store that can never reconcile (any store other than the owner's private iCloud store) is not scanned for copies and never leaves reconciliation pending. Its duplicates are kept, as before.
- Participants still do not reconcile shared duplicates: the existing rule that shared stores never delete copies is unchanged.

No model, migration or CloudKit schema change. The Watch and Siri are unaffected.

## Capabilities

### Modified Capabilities

- `need-identity-safety`: stores that never reconcile do not leave reconciliation pending.
