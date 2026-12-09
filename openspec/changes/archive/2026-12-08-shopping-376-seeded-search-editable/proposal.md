## Why

`Add to Groceries` seeded its search field with the Groceries search text and also kept that text as a hidden filter that editing the field could not remove. Opening the sheet while Groceries searched `mil` and replacing the text with `eggs` showed no results and no `Create` button, with no visible reason (SHOPPING-376).

## What Changes

- The Groceries search text only seeds the sheet's search field. Results, `Create` and the check when an item is chosen use the sheet's own search text alone.
- Store filters, category and `Urgent only` still carry over from Groceries.

Out of scope: the grocery editor's catalog suggestions, which still follow the Groceries search they were opened from.

No Core Data model version, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `add-to-groceries`: the carried-over search is ordinary, editable search text.
