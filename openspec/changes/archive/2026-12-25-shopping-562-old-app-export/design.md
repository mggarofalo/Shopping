## Context

The new app's import (`docs/import-format.md` on the `restart` branch) refuses the whole file when an item names a store, category or person the file lacks, two catalog items share a name ignoring case and surrounding spaces, a name is blank, or a quantity is outside 1 to 99. This app allows repeated names, and synced data can hold blank names, foreign references and large quantities.

## Decisions

- **Owner and boundary.** All new code is in the Shopping (iPhone) target. `NeedService.newAppExport(householdID:listID:)` (shared persistence code, iPhone target only) reads on a committed background context through `readCommitted`. `NewAppExportRow` calls it through `BlockingWriterWork`, so no Core Data read or JSON encoding runs on the main actor.
- **Outstanding list.** The exporter asks `groceryNeedProjection` with an empty filter for the outstanding need IDs and exports exactly those. It derives nothing about fulfilment itself.
- **Names.** `NewAppExportNames` gives each record a trimmed name unique within its kind under the import's comparison (case and surrounding spaces ignored). The first record keeps its name; later ones become `Name (2)`, `Name (3)`, skipping any number already in use. This applies to stores, categories, people and catalog items, because this app treats same-named records as different records. Records are numbered in Settings order (catalog items by name, then UUID).
- **References are by exported name**, so an item can only name a store, category or person the file contains. A store, category or person that is blank-named, has a zero UUID or belongs to another home is not written. An item that referred to such a store keeps `anyStore: false`, so it stays restricted; such a category or person is dropped from the item.
- **Purchase rules.** Any store in this app (`anyStore`, or no saved store) is written with no `stores`. Otherwise the saved stores are written, archived ones included. A restricted item left with no store to name is written with `anyStore: false`, which the import shows as `Unknown store`.
- **One-time entries.** A grocery with no catalog item to carry it is written as a `oneTime` item: an unpromoted one-time grocery, a grocery whose catalog item is archived, and a remembered grocery whose catalog item is missing or unresolved (restricted, no store).
- **Several outstanding groceries for one catalog item** become one `listed`: the grocery with the lowest UUID supplies quantity, note and person, and the listing is Urgent if any of them is.
- **Quantities** above 99 are written as 99; below 1 as no quantity.
- **`Uncategorized`.** A category with that name is not written and its items are written without a category, as the format requires.

## Tests

ShoppingFast unit tests (`NewAppExportTests`, `NewAppExportNamesTests`) build a fixture Home through `NeedService`, export it, and check the JSON both against the expected content and against a copy of the import's refusal rules. The share sheet is system UI and is not driven by a test.
