## Why

Two Groceries messages point at controls that are not there (SHOPPING-405). The name-collision message always says `Choose an existing match above`, but renaming an existing grocery shows no matches, a promotion shows its matches below the message, and a collision with an archived or store-hidden item shows none. The filtered empty state and the editor's store footer tell the user to use `All`, a control that grocery-list-filters and docs/ui-layout.md forbid.

## What Changes

- The collision message names what is on screen: matches above (Suggestions), matches below (`Use existing <name>` while remembering a one-time item), or neither, in which case it says to change the name.
- The filtered empty state says to clear the selected store when one is selected, and only search or filters otherwise.
- The editor's store footer says `Clear the store on Groceries` instead of `Use All on Groceries`.

## Capabilities

### Modified Capabilities

- `grocery-list`: filtered empty-state copy.
- `grocery-item-editor`: suggestions footer and collision copy.

## Impact

`Shopping/Views/GroceriesView.swift`, `Shopping/Views/GroceryEditorView.swift`, their tests.
