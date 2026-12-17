## Why

`Save and Add to List` saved the item, then treated a refused add as success when the item had become unavailable, archived or not eligible for the store: the Catalog tab showed a notice behind the sheet, and the editor played the success haptic and closed (SHOPPING-473).

## What Changes

- A refused add after a committed save is a failure: the editor stays open on the saved item with `Saved to Catalog, but couldn’t add to the list. <reason>` and plays the warning haptic. The reason is the copy the Catalog row's Add already shows for the same refusal.
- Catalog row Add keeps showing those refusals as notices.

No Core Data model version, migration or CloudKit schema change. Watch and Siri are unchanged.

Out of scope: the refusal rules and their reason copy (unchanged), undoing the committed save, and the grocery editor.

## Capabilities

### Modified Capabilities

- `catalog-editor`: a refused add after `Save and Add to List` keeps the editor open with the reason.
