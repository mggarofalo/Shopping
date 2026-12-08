## Why

Leaving a home quarantines its unpublished checkouts and undos: they stay in the shopper's private history but are never sent, even after rejoining (ADR 0002, `Effects from an earlier membership are not sent`). The leave alert says only `You’ll need another invite to rejoin.`, so a member can leave without learning that purchases the household still sees as needed will never reach it. The disclosure view that once warned about this has no caller (SHOPPING-352).

## What Changes

- The leave alert adds `Unsent checkouts and undos won’t reach this home.` when the leave's captured evidence holds an unpublished checkout or undo for this home. Undos whose home is not yet known do not trigger it.
- The unused `HomeLeaveConfirmationView` is deleted.

Out of scope: publishing pending work before leaving, or replaying it after rejoin. The active-home lifecycle forbids the replay, and flushing would need the native leave to wait on sync.

No Core Data model version, migration or CloudKit schema change. iPhone only; the Watch app and Siri actions have no leave action.

## Capabilities

### Modified Capabilities

- `home-membership`: the leave confirmation discloses unsent checkouts and undos.

## Impact

`Shopping/Persistence/HomeLeaveCommand.swift`, `Shopping/App/HomeDetailsModel.swift`, `Shopping/Views/HomeDetailsView.swift`, `docs/design/home-experience.md`.
