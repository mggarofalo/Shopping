## Why

An account home creation that was saved but not acknowledged (for example the app was killed during creation, or a one-tap first home did not end up selected) stays journalled. The next `New Home` resumed that pending command and ignored the typed name, so typing `Cabin` silently produced another `My Home`. (SHOPPING-379)

## What Changes

- `New Home` first finishes and acknowledges any pending creation with its original name and IDs, then creates a new home with the typed name, which opens as before.
- The one-tap first home keeps its pending journal when the new home is not yet selected, so tapping `Create Home` again replays the same home rather than making a duplicate.

Out of scope: resuming account creations at launch, and telling the user that a pending home was finished (it appears in Homes).

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `home-lifecycle`: `New Home` always creates the typed name, after finishing any pending creation.

## Impact

New `PersistenceBootstrap.createHomeFinishingPending(name:)`, `HomeEntryCommands`, `NewHomeView` in `HomeSelectionView.swift`.
