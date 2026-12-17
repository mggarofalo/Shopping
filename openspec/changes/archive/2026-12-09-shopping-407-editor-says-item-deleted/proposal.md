## Why

When the item open in the catalog editor was deleted on another device, Save and `Save and Add to List` greyed out with no message, so the user could not tell why Save stopped working. `This catalog item is no longer available. Your draft has been kept.` appeared only when the delete raced a save (SHOPPING-407).

## What Changes

- While the editor's home is available, no write is running and the edited item is gone, the editor shows `This catalog item is no longer available. Your draft has been kept.` (`shopping.catalog.itemUnavailable`) under the form, once, not repeated when a failed save already shows the same text.

## Capabilities

### Modified Capabilities

- `catalog-editor`: the editor says why Save is disabled when the item was deleted elsewhere.

## Impact

`Shopping/Views/CatalogEditorView.swift`. No model or sync change.
