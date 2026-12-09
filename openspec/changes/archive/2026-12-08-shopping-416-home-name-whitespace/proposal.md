## Why

Same-name home matching trimmed only leading and trailing whitespace (SHOPPING-416), so `My Home` and `My  Home` looked identical in Homes but got no distinguishing context.

## What Changes

- Same-name matching also collapses inner runs of whitespace to one space before comparing. Saved names are unchanged.

Out of scope: how names are saved or validated. No Core Data model version, migration or CloudKit schema change. iPhone app only; the Watch and Siri do not show home labels.

## Capabilities

### Modified Capabilities

- `home-lifecycle`: same-name matching ignores inner whitespace differences.

## Impact

`Shopping/Persistence/HomePresentationName.swift`, `ShoppingTests/ActiveHomeCoordinatorTests.swift`.
