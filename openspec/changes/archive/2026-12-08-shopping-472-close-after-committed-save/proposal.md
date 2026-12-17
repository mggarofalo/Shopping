## Why

When the user switched home while a catalog save was being written, the save stood but the editor returned before finishing: it stayed open saying `This household is unavailable. Your draft is still here.`, although a plain save had already cleared the draft and a second Save could edit the item again from the wrong home (SHOPPING-472). The grocery editor always ends after a committed write.

## What Changes

- After a committed save the catalog editor always closes, as the grocery editor does. When the home changed during the save, nothing is added to the list, no toast is shown and no haptic plays.

No Core Data model version, migration or CloudKit schema change. Watch and Siri are unchanged.

Out of scope: a home change before the save commits (unchanged), moving the saved item to the new home, and the grocery editor, which already closes.

## Capabilities

### Modified Capabilities

- `catalog-editor`: a save that commits after a home change closes the editor.
