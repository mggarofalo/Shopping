## Why

SHOPPING-388: the Watch's history-refresh or invitation message cleared only when the account changed or the app relaunched, and any message, including `Invitation accepted…`, made the sync button read `Sync needs attention`. One transient history failure or a successful acceptance therefore kept the warning up indefinitely.

## What Changes

- `Invitation accepted. Waiting for your household to arrive.` is information: it shows in sync details but does not make the button read `Sync needs attention`.
- A history-refresh failure clears at the next successful history import. The acceptance message clears once an import brings changes.
- Refusals and the store-close message still stay until replaced, the account changes or the app relaunches.

Out of scope: the post-acceptance join check (SHOPPING-463).

## Capabilities

### Modified Capabilities

- `watch-sync`: sync button title and when sync details messages clear.

## Impact

- ShoppingWatch only (`WatchSyncStatus`, `WatchPersistenceBootstrap`). No iPhone or Siri change.
- No Core Data model version, migration or CloudKit schema change.
