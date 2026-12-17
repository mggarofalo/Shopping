## Why

The three Settings management screens (Stores, Categories, People) disagreed in three places, and SHOPPING-437 asked for one behaviour. The user chose:

- D1: lock the selection bar while a batch runs, and drop the batch if the selection changed meanwhile, on all three screens (People only did this; a double tap on Stores or Categories could start two batches).
- D2: one batch result title, `Batch update complete`, everywhere, and a separate `Person archived` alert when a single delete became an archive, like `Store archived`.
- D3: when Delete finds a store still in use, ask `Archive <name>?` as People already does, and never style the archive button as destructive.

## What Changes

- All three screens lock their bar during a batch and drop a batch whose selection changed.
- People's batch result alert reads `Batch update complete`; a person delete that became an archive shows `Person archived`.
- Stores' in-use delete alert is titled `Archive <name>?`; People's `Archive person` button loses its destructive role.
- `ManagementEntity.Settings`, which held these differences, is deleted.

Out of scope: the Undo timing of category merges (SHOPPING-436, D4) and the Add category haptic (SHOPPING-513, D5).

## Capabilities

### New Capabilities

### Modified Capabilities
- `metadata-management`: the selection bar lock and the batch result title apply to every screen.
- `household-metadata`: the in-use store prompt, the archive button style and the person archived-instead alert.

## Impact

`ManagementListModel`, `ManagementEntity`, and the People, Stores and Categories management views. No Core Data model version, migration or CloudKit schema change. iPhone only; the Watch app and Siri actions are unaffected.
