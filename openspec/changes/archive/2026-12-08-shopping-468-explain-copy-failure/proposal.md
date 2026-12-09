## Why

When a `Use iCloud` copy fails after the app has switched to the account, the failure was stored in the general setup error. The only screen that shows that error is the device-local Home Settings, which cannot be opened from account mode, and switching back to the local home clears it. The copy stays journalled and `Use iCloud` shows again, but nothing ever explains why the iCloud home did not appear. (SHOPPING-468)

## What Changes

- A copy failure after the switch is kept as its own message, `The copy to iCloud didn’t finish: <reason> Tap Use iCloud on this home to try again.`, which survives switching between the account and the device-local home.
- Homes shows it under the `On This iPhone` row (identifier `shopping.home.copyError`), and the device-local Home Settings shows it too.
- The message clears when a copy finishes or a new `Use iCloud` starts.
- The copy still stays journalled and resumes only when `Use iCloud` is tapped again.

Out of scope: keeping the message across a relaunch, automatic retry, and the content of the copy (SHOPPING-353, SHOPPING-367).

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `device-local-home`: a copy failure after the switch is explained instead of hidden.

## Impact

`PersistenceBootstrap` (resume failure path, new `retainedCopyFailure`), `HomeSelectionView`, `LocalHomeSettingsView`.
