## Why

`Saved carts` rows are ordered by home UUID, and each row's three-title summary is taken from a dictionary with no order, so rows look randomly ordered and a cart with more than three entries can name different items between launches (SHOPPING-400).

## What Changes

- The personal cart read returns entries by title in Finder order, then grocery ID, so every reader gets a stable order.
- `Saved carts` rows are ordered by their home label in Finder order, then home and list ID, and the summary names the first three titles in that order.
- Row building moves out of the view into `PersonalCartService.savedCartRows(includedScopes:)` so it can be tested.

Out of scope: which homes are listed and the `Purchase history` summary (SHOPPING-421). No Core Data model version, migration or CloudKit schema change. The Watch reads the same cart and gets the same stable order; Siri is unaffected.

## Capabilities

### Modified Capabilities

- `saved-carts`: row and summary order.

## Impact

`PersonalCartReducer.swift`, `PersonalCartService+SavedHomeDisplay.swift`, `SavedCartHomeDisplay.swift`, `PersonalRetainedCartsView.swift`, `PersonalCartServiceTests.swift`.
