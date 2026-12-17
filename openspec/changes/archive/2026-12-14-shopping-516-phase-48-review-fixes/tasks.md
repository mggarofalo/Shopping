## 1. CI and guidance

- [x] 1.1 Make the `Watch Tests` job advisory (`continue-on-error: true`), document it, and add a workflow contract test (SHOPPING-459 review)
- [x] 1.2 `Any store` in AGENTS.md and PLANE.md; two quick-action identities in docs/test-ownership.md; drop `GroceriesView` from the detached-writer debt example in docs/ui-responsiveness.md
- [x] 1.3 Fix main-spec scenarios that contradict their body or requirement (watch-app, purchase-history, saved-carts, grocery-needs)

## 2. App

- [x] 2.1 Add `AccentFillColor` and use it for accent swipe actions and prominent buttons; extend `AppPresentationTests` to check white on the fill (SHOPPING-428 review)
- [x] 2.2 Narrow home-membership "Command feedback beside the command" to named-invitation failures on the invitation page or name sheet (SHOPPING-417 review)
- [x] 2.3 Move the category picker's result mapping into a testable function and test that a stale failure leaves the picker alone (SHOPPING-409 review)
- [x] 2.4 Render My cart rows with an `Equatable` label and `.equatable()`, and cover an unchanged refresh in `ListScrollingWorkTests` (SHOPPING-426 review)

## 3. Validation

- [x] 3.1 Touched test classes, full `ShoppingFast`, `openspec validate --all --strict`
