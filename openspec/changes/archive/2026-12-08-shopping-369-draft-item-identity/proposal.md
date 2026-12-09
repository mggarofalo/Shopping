## Why

New-item editor drafts shared one key per editor, so an abandoned draft replaced a name passed to the next editor, and a catalog draft could carry a real item ID into a new-item editor, where Save then edited that item (SHOPPING-369).

SHOPPING-348 already stops the prefill cases: a dismissed editor leaves no draft, and a draft opened with other values (including another prefilled name) is discarded. What remains is the catalog draft's recorded item.

## What Changes

- The catalog editor ignores a draft whose recorded item differs from the item it was opened for, so a new-item editor never restores an item ID and reopening `Milk` never edits `Oat milk`.

Out of scope: draft retention rules (SHOPPING-348) and device-local drafts (SHOPPING-370).

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions have no catalog editor and are unchanged.

## Capabilities

### Modified Capabilities

- `catalog-editor`: a draft is restored only into an editor for the item it records.
