## Why

A grocery added from the catalog copied the item's notes into its own purchase notes, so `Coffee` with item notes `Decaf only` showed the text twice in the editor: under item notes and again under the grocery's notes (SHOPPING-397). Asked whether the copy was wanted, the user picked "Don't copy": catalog notes stay on the catalog item and are shown from there; a grocery's temporary notes start empty.

## What Changes

- A remembered grocery created by Add to Groceries, by Add to list in Catalog, by category fill, by Siri or by choosing a catalog suggestion in the editor starts with empty purchase notes. The catalog item's notes are unchanged and still show in the editor from the item.
- Copying a catalog item into a one-time grocery is unchanged: that grocery has no catalog item to show notes from.

## Capabilities

### Modified Capabilities

- `grocery-needs`: catalog adds no longer seed purchase notes.
- `add-to-groceries`: choosing an item adds a grocery without the item's notes.
- `category-intelligence`: category fill adds groceries without the items' notes.
- `siri-actions`: a Siri add creates a grocery without the item's notes.

## Impact

`Shopping/Persistence/NeedService.swift` (`applyCatalogAdd`, `applyCatalogSuggestion`) and their tests. No model, migration or CloudKit change; existing groceries keep the notes they have.
