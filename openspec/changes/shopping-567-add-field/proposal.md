## Why

Follow-ups on the add fields (SHOPPING-567), found while measuring the app (SHOPPING-563). The user's complaint about the old app was "slow interactions (multiple automatic sheet/selection/focus actions in sequence with delays in between)"; an add field that loses a name or ignores a choice without a word is the same kind of fault.

## What Changes

- Names typed straight through Return, faster than the screen redraws, are each added whole. Before, the next key could land in the field before it was emptied, and two names were added as one.
- The category and store controls of the add bar are not offered while the typed name is a catalog item's, because that add lists the item with its saved category and stores. Before, a choice made there was dropped without a word.
- Settings' add rows keep the keyboard up across Return; they dropped and raised it on each one.
- The `import` spec names the Import button on the empty grocery list, which the app already shows.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `grocery-list`: Return empties the add field at once; when the category and store controls are offered.
- `household-settings`: the add field keeps the keyboard across Return.
- `import`: Import is also offered on the empty list of a Home with no items.

## Impact

- `App/Shared/AddField.swift` (moved from `App/Groceries`, now also Settings' add row), `App/Groceries/AddBar.swift`, `App/Settings/EntriesView.swift`, two UI test files. No package change.
