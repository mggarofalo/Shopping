## 1. Package

- [x] 1.1 Create `Packages/ShoppingKit` with the ShoppingCore, ShoppingStore and ShoppingFixtures targets
- [x] 1.2 ShoppingCore: records, commands with typed refusals, rows and sections, the add field's matches, undo and overwrite detection, with a test per existing spec scenario
- [x] 1.3 ShoppingStore: `HomeStore` and `HomeState`, with tests for save, relaunch, rollback and the launch read
- [x] 1.4 ShoppingFixtures: the four fixture Homes and their loaders

## 2. Behaviour this change specifies

- [x] 2.1 `Uncategorized` last and name order within a category, with tests
- [x] 2.2 Match order and the limit of 8, with tests
- [x] 2.3 Removing from the list empties carts; removing a one-time item discards it, with tests
- [x] 2.4 Unique category and people names, with tests
- [x] 2.5 `Buy anyway` while the item is off the list, with tests
- [x] 2.6 The import format, `docs/import-format.md`, refused exports, `Unknown store` restrictions and one-time items, with tests
