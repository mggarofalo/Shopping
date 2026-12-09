## Why

My cart's `Check out (N)` captured its entries in the order the cart read returned them, not the order My cart shows, so the `Check out` sheet listed items in a different order from My cart (SHOPPING-401, a regression against SHOPPING-84).

## What Changes

- `Check out (N)` captures entries in My cart's displayed order: category groups in Settings order, then titles in Finder order. The sheet lists captures in that order.
- My cart's grouping moves into `PersonalCartView.sections(_:categories:)` so the order can be tested. No change to the grouping itself.

Out of scope: row content and sorting within a category (SHOPPING-426). No Core Data model version, migration or CloudKit schema change. iPhone only; the Watch checkout is already ordered.

## Capabilities

### Modified Capabilities

- `personal-checkout`: the `Check out` sheet lists captures in My cart's order.

## Impact

`Shopping/Views/PersonalCartView.swift`, `ShoppingTests/PersonalCartServiceTests.swift`.
