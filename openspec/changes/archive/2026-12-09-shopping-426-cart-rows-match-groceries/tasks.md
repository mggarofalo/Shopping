## 1. Refactor

- [x] 1.1 Move Groceries row content into `GroceryRowDetails` and `GroceryRowSupportingDetails`; Groceries unchanged

## 2. My cart rows

- [x] 2.1 `GroceryRowContext.model(forCartEntry:...)` with the cart quantity and a saved-details fallback; My cart renders it and sorts Urgent first; tests for content, fallback and order

## 3. Checks

- [x] 3.1 Targeted tests and `openspec validate shopping-426-cart-rows-match-groceries --strict`
