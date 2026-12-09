## Why

SHOPPING-351: once a home was saved in the Watch's selection file, the Watch never left it. After that home was deleted or left, the Watch showed `Set up Shopping` (or an empty `Saved Home`) indefinitely, even with other homes synced. It also picked homes by lowest UUID without the iPhone's discovery rules, so it could choose a deleted home or an incomplete or duplicate root.

The user decided the Watch should follow the iPhone: use the Home selected on the iPhone and move automatically to another Home when its own is deleted or left, with no new Watch screen.

## What Changes

- The Watch considers only homes the iPhone's home discovery offers: complete, unique roots that are not deleted, left or lost. The discovery code is shared with the Watch target, not copied.
- When the saved home is deleted, left or gone, the Watch moves to another such home (lowest UUID) and saves that choice. A home that becomes read-only is kept.
- With no such home, the Watch shows the saved home's retained cart or history as `Saved Home`, else another retained one, else `Set up Shopping`.

Out of scope: following the iPhone's *selected* Home. The iPhone's selection is not available to the Watch today; carrying it needs a new channel between the apps, which is an architecture decision for its own issue. Until then the Watch chooses among the same homes by its own saved choice. No Watch home chooser is added.

## Capabilities

### Modified Capabilities

- `watch-app`: how the Watch picks and leaves its home.

## Impact

- ShoppingWatch (`WatchPersistentProjection`, `PersistentWatchShoppingService`). `HomeDiscoveryService.swift` is now compiled into the Watch target too; its result types moved there from `ActiveHomeCoordinator.swift`, with no iPhone behaviour change.
- No Core Data model version, migration or CloudKit schema change.
