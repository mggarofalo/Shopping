## Why

Archive from the catalog editor always asked `Archive this catalog item?` with `Unsaved edits in this form will be discarded.`, even when the form had no edits, so a reversible archive asked for confirmation and warned about edits that did not exist (SHOPPING-408). Restore already applied at once when the form was unchanged.

## What Changes

- `Archive item` applies at once when the form has no edits, like `Restore item`. With edits, both still confirm and warn that the edits will be discarded.

## Capabilities

### Modified Capabilities

- `catalog-editor`: Archive confirms only when the form has edits.

## Impact

`Shopping/Views/CatalogEditorView.swift` and the Catalog archive UI test. No model or sync change.
