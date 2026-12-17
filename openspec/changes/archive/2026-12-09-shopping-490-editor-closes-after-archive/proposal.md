## Why

When the open Home changed while an Archive or Restore from the catalog editor was being written, the write committed but the editor stayed open, showing the item in its old state with its draft still kept (SHOPPING-490, found in Phase 47 review). Save already ends the editor in that case.

## What Changes

- A completed Archive or Restore closes the catalog editor and discards its draft even when the Home changed meanwhile. It still skips the Catalog refresh callback that belongs to the old Home, as Save does.

## Capabilities

### Modified Capabilities

- `catalog-editor`: a completed archive or restore closes the editor whatever Home is open by then.

## Impact

`Shopping/Views/CatalogEditorView.swift` (`archive(_:)`). No model or sync change.
