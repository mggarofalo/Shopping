## Why

Saving a catalog item from the Catalog editor, and remembering a one-time grocery as a new catalog item, stored the raw `Any store` flag, while every other catalog save stored the validated one. With `Any store` off and no stores the item still read as `Any store`, but synced data differed by save path (SHOPPING-480).

## What Changes

- Both paths store `Any store` on when the item has no explicit stores, as the other catalog saves do. Nothing changes on screen.

No Core Data model, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `store-eligibility`: every catalog save stores the same purchase rule for an item with no stores.
