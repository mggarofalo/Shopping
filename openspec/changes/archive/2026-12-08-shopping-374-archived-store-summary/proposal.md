## Why

`Add to Groceries` built its store summary from active stores only, while Catalog rows include archived stores. An item restricted only to an archived store read `Unresolved purchase rules` in the sheet and `Costco (archived)` in Catalog, and an item with an active and an archived store silently lost the archived one (SHOPPING-374).

## What Changes

- `Add to Groceries` result rows build their store summary with the same code as Catalog rows, so archived stores read `<name> (archived)` and the two screens agree.

Out of scope: which items are listed. An archived-only item is still listed only when no store filter excludes it, as before.

No Core Data model version, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `add-to-groceries`: result rows use the Catalog row store summary.
- `store-eligibility`: where the summary is read names the shared summary for `Add to Groceries`.
