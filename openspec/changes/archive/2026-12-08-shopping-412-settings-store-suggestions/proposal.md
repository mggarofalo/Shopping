## Why

`Add store` in Settings used the plain name editor, so it never offered an existing or archived store with the typed name and the user could create a duplicate or miss a store they could restore (SHOPPING-412). Store suggestions shipped with SHOPPING-17 and were dropped when the screen was rebuilt. Asked whether that was deliberate, the user picked "Bring suggestions back".

## What Changes

- `Add store` in Settings lists the home's stores whose name contains the typed text under `Existing stores`, using the same match as the editor's `Add store` sheet.
- An active store reads `Use <name>` and closes the sheet without creating a store; an archived one reads `Restore <name>`, restores it and closes the sheet.

No Core Data model, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `metadata-management`: Settings `Add store` offers existing and archived stores.
