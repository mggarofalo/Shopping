## Why

SHOPPING-463: after CloudKit accepted a household share, the Watch ran the join check again and rechecked the account. If either failed, sync details reported the invitation as refused (the leave or "still arriving" text, or an account change) for a share CloudKit had already accepted.

## What Changes

- Once CloudKit has accepted the share, a later check failure is reported as `Invitation accepted.` followed by the reason, and needs attention. It never reads as a refusal.
- That warning clears the same way as the acceptance message, once an import brings changes.
- The checks before acceptance, and their refusal messages, are unchanged.

Out of scope: the iPhone's invitation flow, which reports its own outcome.

## Capabilities

### Modified Capabilities

- `watch-sync`: invitation outcome after acceptance and when it clears.

## Impact

- ShoppingWatch only (`WatchSyncStatus.swift`'s `WatchSyncNote`, `WatchPersistenceBootstrap`). No iPhone or Siri change.
- No Core Data model version, migration or CloudKit schema change.
