## Why

After each persistent-history pass the app rediscovers homes. A failure in that rediscovery was caught together with history failures and retired the open stores into `Groceries unavailable`, so a transient discovery error closed the user's groceries. The softer `Couldn’t load homes` state, meant for exactly this, never appeared on this path. (SHOPPING-465)

## What Changes

- A home-discovery failure after a history pass is recorded like any other discovery failure: the open stores stay mounted, the waiting screen shows `Couldn’t load homes`, and the rest of the post-pass work (cart refresh, pending cart work) still runs.
- History failures, and account failures found while applying the rediscovered homes, still retire the stores into `Groceries unavailable`.

Out of scope: retrying discovery automatically, and any change to the `Couldn’t load homes` screen itself.

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `persistence-recovery`: rediscovery failure after a history pass no longer counts as a history failure.

## Impact

`PersistenceBootstrap.consumeHistory` and `refreshHomes`.
