## Why

SHOPPING-387: `Set up Shopping` showed only the household-waiting or iCloud failure text and has no sync button, so a new participant never saw `Invitation accepted…`, `The household invitation could not be accepted…` or `Finish leaving this home…`. When the previous account's store could not be closed, it showed the generic `Saved shopping data could not be opened…` instead of the specific sentence.

## What Changes

- While no home is shown, `Set up Shopping` shows the current invitation or history message, followed by an iCloud failure sentence if there is one, in place of the generic waiting text.
- When the previous account's store could not be closed, `Set up Shopping` shows `The previous account store could not be closed. Relaunch Shopping to retry.`

Out of scope: when sync messages clear (SHOPPING-388), the post-acceptance join check (SHOPPING-463). The setup screen still has no sync button.

## Capabilities

### Modified Capabilities

- `watch-app`: setup screen messages.
- `watch-sync`: where invitation outcomes are shown.

## Impact

- ShoppingWatch only (`WatchPersistenceBootstrap`, `PersistentWatchShoppingService`). No iPhone or Siri change.
- No Core Data model version, migration or CloudKit schema change.
