## Why

When a device in account mode has no usable iCloud account (signed out, restricted, or unreachable with no saved binding), opening the account store fails into the generic `Groceries unavailable` screen. The real cause is hidden under `Technical details`, `Retry` repeats the same failing open, and the saved launch mode stays `account`, so every relaunch fails the same way even when a device-local home is kept on this iPhone. The root `Home unavailable` screen for a missing account session gives no sign-in guidance either. (SHOPPING-350)

## What Changes

- An account-open failure caused by the iCloud account shows `iCloud account unavailable` with sign-in guidance as the description, instead of the generic store-failure text.
- When this device keeps a device-local home, the screen also offers `Open <home name>`, which opens that home and saves it as the launch route, so relaunching no longer fails.
- The root `Home unavailable` screen for a missing account session adds `Sign in to iCloud in iPhone Settings, then check again.`

Out of scope: changing how the account provider decides an account is unusable, automatic recovery when the user signs back in, and store failures that are not caused by the account.

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `persistence-recovery`: account-open failures get account-specific guidance and a route to the device-local home.
- `home-lifecycle`: the account-unavailable root screen gains sign-in guidance.

## Impact

`PersistenceBootstrap` (account-open failure path, new open-device-home command), `PersistenceRecoveryView`, a new `PersistenceRecoveryPresentation` value, `PersistenceRootView`.
