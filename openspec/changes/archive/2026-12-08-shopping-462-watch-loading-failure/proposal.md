## Why

SHOPPING-462: a read error before the Watch's first snapshot only raised an alert, so the screen stayed on `Loading groceries` with no `Try again`. Each read also wrote the saved store choice before returning, so a selection file that could not be written failed every read and left the Watch unusable.

## What Changes

- When no snapshot has loaded yet, a failed read shows `Groceries unavailable` with the error and `Try again` instead of keeping the spinner. A failed reread after groceries were shown still keeps the screen and shows the alert.
- Saving the selected store is best effort: a failed write is logged and the read still returns its snapshot. The choice is written again on the next read.

Out of scope: setup-screen sync messages (SHOPPING-387), the account wait at launch (SHOPPING-390).

## Capabilities

### Modified Capabilities

- `watch-app`: loading screen and failed-read behaviour; selected-store saving.

## Impact

- ShoppingWatch only (`WatchShoppingSession`, `PersistentWatchShoppingService`). No iPhone or Siri change.
- No Core Data model version, migration or CloudKit schema change.
