## Why

After `Create` in `Add to Groceries`, the add check still required the saved item's name to contain both the Groceries search text and the sheet's search text. Correcting a typo (`sparkling watr` to `Sparkling water`) saved the item but added nothing, and every mismatch, including a changed category, was reported as `Skipped 1 unavailable at this store.` even with no store selected (SHOPPING-375). The Siri create handoff uses the same path.

## What Changes

- A created item is no longer checked against any search text: the user named it on purpose.
- It must still match the captured store filters, category and `Urgent only`. A selected store it cannot be bought at still reports `Skipped 1 unavailable at this store.`; any other mismatch says `It doesn’t match the filters Groceries is showing.`

No Core Data model version, migration or CloudKit schema change. The captured add disposition gains an `outsideFilters` value, used only by this flow. Watch and Siri actions are unchanged apart from the shared create handoff.

Out of scope: how existing catalog items are matched and added from the sheet (SHOPPING-376 owns the sheet's search), store eligibility rules themselves, and the Create form.

## Capabilities

### Modified Capabilities

- `add-to-groceries`: a created item is added whatever its name, and a filter mismatch gives its real reason.
