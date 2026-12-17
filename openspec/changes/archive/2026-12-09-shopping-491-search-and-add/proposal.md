## Why

On iOS 26 and later an active search replaces the Groceries navigation bar with the search field and a close button, so `Add item` disappears while the user is searching (SHOPPING-491, verified on the iOS 27.2 simulator). The add-to-groceries scenario "Search carried over" (Groceries is searching `yog` and the user taps `Add item`) could not happen: closing search clears the text.

## What Changes

- Groceries keeps its navigation bar title and buttons, including `Add item`, while search is active (`searchPresentationToolbarBehavior(.avoidHidingContent)`, iOS 17.1 and later).

## Capabilities

### Modified Capabilities

- `grocery-list-filters`: the Groceries search keeps `Add item` reachable while active.

## Impact

`Shopping/Views/GroceriesView.swift`, `Shopping/Views/ShoppingListStyle.swift`, `ShoppingTests/SearchPresentationUITests.swift`. In cart, My cart and Catalog searches are unchanged.
