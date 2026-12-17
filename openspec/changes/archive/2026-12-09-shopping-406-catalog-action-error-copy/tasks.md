## 1. Fix

- [x] 1.1 `CatalogErrorCopy.actionMessage` without draft wording; Catalog and Add to Groceries use it, the catalog editor keeps `message`
- [x] 1.2 Unit test: action copy never mentions a draft, editor copy still does

## 2. Checks

- [x] 2.1 Build, `AppPresentationTests`, `openspec validate shopping-406-catalog-action-error-copy --strict`
