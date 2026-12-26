## 1. Export file

- [x] 1.1 Add `NewAppExportFile` (the `shopping-export-1` types) and `NewAppExportNames` with unit tests for trimming, numbering and blank names.
- [x] 1.2 Add `NeedService.newAppExport(householdID:listID:)` with fixture-Home tests: archived store in use, restricted item with no store, one-time grocery, repeated names, grocery in a cart, archived catalog item, quantity limits, and the import's refusal rules.

## 2. Settings

- [x] 2.1 Add the `Export for the new app` row (`shopping.settings.newAppExport`) that builds the file off the main actor and presents the share sheet, with a `#Preview`.

## 3. Validation

- [x] 3.1 `openspec validate shopping-562-old-app-export --strict`, focused tests and ShoppingFast pass.
