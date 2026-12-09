## Why

The root screen's replacement notice bar appeared only when a replacement, retry or recovery check had failed in the current run of the app. At launch, recovery clears the error and stores the interrupted record, so after a relaunch an interrupted starter Home replacement was visible only inside Homes, and nothing pointed the user there. (SHOPPING-467)

## What Changes

- The bar (`shopping.replacement.notice`) also shows whenever an unfinished replacement is recorded for the current account and no replacement work is running, including one found at launch. It reads `Replacement needs attention.` and opens Homes.
- Failures in the current run still show the bar as before, including `My Home was kept.` for a kept starter.
- The bar never shows while a replacement, retry or keep is running, including while its store transition is in progress.

Out of scope: the Homes section's wording and actions, and finished replacements (completed or kept without a failure), which stay visible only in Homes.

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `device-local-home`: the replacement notice covers an interrupted replacement found at launch.

## Impact

New `HomeReplacementNotice` value, `PersistenceBootstrap.replacementNotice`, `PersistenceRootView`.
