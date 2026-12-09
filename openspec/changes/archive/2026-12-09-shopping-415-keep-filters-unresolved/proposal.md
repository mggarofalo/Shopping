## Why

Groceries and `In cart` check the saved store and filters against the active stores and categories of the selected list. While that list is unresolved (for example duplicate list records during a sync), the active sets are empty, so the check drops every saved store and category and persists the empty view, erasing the home's saved store and filters (SHOPPING-415).

## What Changes

- `GroceryNavigationState.configure` takes `activeStoreIDs: nil` while the list is unresolved: the saved view is restored but not checked, changed or saved. Both screens pass nil until the list resolves; the check runs when it does.

## Capabilities

### Modified Capabilities

- `grocery-list-filters`: inactive stores and categories are dropped only once the list is resolved.

## Impact

`Shopping/App/GroceryNavigationState.swift`, `Shopping/Views/GroceriesView.swift`, `Shopping/Views/ChecklistViews.swift`, `ShoppingTests/GroceryNavigationStateTests.swift`.
