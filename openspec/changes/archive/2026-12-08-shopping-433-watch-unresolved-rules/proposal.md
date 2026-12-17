## Why

A Watch cart entry whose purchase rules can't be resolved has no Any store flag, so the store test matched first and the card said `No eligible store is available. You can remove this saved entry.` instead of telling the shopper to wait for synchronization (SHOPPING-433).

## What Changes

- Unresolved purchase rules are checked before the store test, so such an entry says `Purchase rules are unavailable. Remove this saved entry or wait for synchronization.` whether or not one of its stores is active.

No Core Data model, migration or CloudKit schema change. iPhone and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `watch-app`: unresolved rules win over the no-active-store reason.
