## Why

If a Clear carted save committed but the screen got an error, `Retry` replayed the saved clear, which returned 0 cleared, so the toast read `Checked out 0; skipped N changed items` although all N were cleared (SHOPPING-424).

## What Changes

- Replaying a saved clear operation returns the number of groceries that operation cleared, so a retry reports the original result. It still clears nothing more.

Out of scope: other Clear carted copy. No Core Data model version, migration or CloudKit schema change. iPhone only.

## Capabilities

### Modified Capabilities

- `legacy-cart`: a replayed clear reports the original count.

## Impact

`Shopping/Persistence/NeedService.swift` (`clearCarted(using:)`), a test.
