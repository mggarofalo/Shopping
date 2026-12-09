## Why

A one-time grocery whose category was archived saves normally, because a save may keep the grocery's own archived category. Remembering it with `Create new` refused that same category with `categoryNotFound`, so the user had to pick another category to remember it (SHOPPING-471).

## What Changes

- `Create new` accepts the one-time need's current category even when it is archived, as a plain one-time save does and as the catalog editor does for an item's own category. Any other archived category is still refused.

Out of scope: archived stores in the same flow (SHOPPING-368).

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions cannot remember a one-time grocery and are unchanged.

## Capabilities

### Modified Capabilities

- `grocery-needs`: `Create new` keeps the need's own archived category.
