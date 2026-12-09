## Why

`Claim as mine` added an old cart entry to the shopper's cart without the home-access check that `Add to cart` applies (SHOPPING-423). In a read-only or lost home, or after leaving it, `Add to cart` is refused but a claim added the entry, so the two ways of adding disagreed.

## What Changes

- `Claim as mine` runs the same access rule as `Add to cart`, through one shared `PersonalCartService.addAuthority(householdID:listID:repository:)`: in a read-only or lost home, or one whose effects may not be published, the claim fails with `Add to cart`'s error, records nothing and the entry stays pending.
- A claimed cart entry records the home authority it was added under, like any other add.

Out of scope: `Discard old cart status`, which changes no cart and stays allowed. No Core Data model version, migration or CloudKit schema change. iPhone only.

## Capabilities

### Modified Capabilities

- `legacy-cart`: a claim needs the access an add needs.

## Impact

`PersonalCartCommands.swift`, `LegacyCartMigration.swift`, `PersonalCartServiceTests.swift`.
