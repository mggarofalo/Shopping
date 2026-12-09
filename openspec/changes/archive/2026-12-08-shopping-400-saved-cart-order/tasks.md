## 1. Refactor

- [x] 1.1 Move saved-cart row building into `PersonalCartService.savedCartRows(includedScopes:)`

## 2. Order

- [x] 2.1 Reducer sorts entries by title then grocery ID; rows sort by label then IDs; test entry order, row order and summary

## 3. Checks

- [x] 3.1 Targeted tests and `openspec validate shopping-400-saved-cart-order --strict`
