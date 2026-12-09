## Why

When a starter Home replacement stopped and kept the starter on its own, because the starter changed or the user's Home choice changed, Homes said only `My Home was kept.` (SHOPPING-419). The user was not told why, and the same words followed their own `Keep My Home`.

## What Changes

- A replacement record stores why the starter was kept: the user chose Keep, the starter changed, or the Home choice changed. Records saved by older builds have no reason and read as before.
- Homes' `Starter Home replacement` status says `My Home was kept because it changed.` or `My Home was kept because your Home choice changed.`; a kept-by-choice starter still reads `My Home was kept.`
- The top bar keeps its short `My Home was kept.` and still opens Homes, where the reason shows.

Out of scope: the replacement flow itself and its other copy. No Core Data model version, migration or CloudKit schema change; the replacement journal is a local file and an older build ignores the new optional field. iPhone app only.

## Capabilities

### Modified Capabilities

- `device-local-home`: a kept starter's status says why it was kept.

## Impact

`Shopping/App/HomeReplacementCommand.swift`, `HomeReplacementCoordinator.swift`, `Shopping/Views/HomeReplacementStatusSection.swift`, `ShoppingTests/HomeReplacementCoordinatorTests.swift`, `ShoppingTests/HomeReplacementUITests.swift`.
