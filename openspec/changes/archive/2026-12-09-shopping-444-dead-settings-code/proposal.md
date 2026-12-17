## Why

Settings and management code had no product caller: two preview-only views, a Stores alert branch that cannot show, an unused select-all helper, category commands the screens never call (`setCategory(itemID:)`, `removeCategory`, category batch delete) with tests proving them instead of the merge commands the app runs, and home-change handlers that never fire because a home change rebuilds the whole tab tree (app-shell) (SHOPPING-444).

## What Changes

- Remove `HouseholdSettingsSection`, `HomeSummaryLink`, the Stores `Archive <name>?` alert branch and its `requestedDeletion` flag, `toggleAll`, the Stores, Categories and People `onChange(of: selection)` handlers, `NeedService.setCategory(itemID:categoryID:)`, `removeCategory` and the category branch of batch delete.
- Port the tests to the commands the app uses: category deletes go through the category merge to Uncategorized, category changes through the catalog save.
- The selection-mode requirement states the rebuild as the contract. Nothing changes for users.

## Capabilities

### Modified Capabilities

- `metadata-management`: a home change rebuilds the screens instead of each screen clearing its own state.
