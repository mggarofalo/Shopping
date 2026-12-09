## Why

The editor's `Add store` sheet treated a running save as an unavailable home, so `This household is unavailable. Your store draft is still here.` flashed during every normal save or `Use <name>` (SHOPPING-394).

## What Changes

- The unavailable note shows only when the home is not available. A running save still disables Save and the `Existing stores` choices, without the note.

No Core Data model, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `metadata-management`: the `Add store` note no longer appears while a save runs.
