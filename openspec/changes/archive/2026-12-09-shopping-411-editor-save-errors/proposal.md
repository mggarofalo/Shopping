## Why

A failed save in the Stores, Categories or People name editor raised its alert on the screen behind the open sheet, where SwiftUI may not present it until the sheet closes, so the failure could show nothing (SHOPPING-411).

## What Changes

- A failed save (or a failed `Use` or `Restore` in Settings `Add store`) shows the error's description in red inside the name editor, with the draft kept, as the editor `Add store` sheet already does. The message clears when the next save starts or the sheet closes.
- Other management failures keep their `Couldn’t update …` alert.

No Core Data model, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `metadata-management`: name editor save failures appear in the sheet.
