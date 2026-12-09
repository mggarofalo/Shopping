## Why

When no catalog name matches exactly, both Siri add actions fall back to a substring match and add a lone result without asking: `ice` adds `Rice`, and `milk` adds `Buttermilk` when there is no `Milk` item. The reply names the item, but by then it is on the list and there is no undo by voice (SHOPPING-357).

The user decided this on 2026-12-07 (p47 decisions, SHOPPING-357): asked "What should Siri do with a partial name match?", they picked "Confirm partial matches": an exact name match is added at once; a partial match asks "Did you mean Oat milk?" first.

## What Changes

- A single catalog item that matches the spoken name only in part is no longer added at once. `Add item` and `Add grocery by voice` first ask `Did you mean <name>?`; confirming adds it with the usual reply, declining adds nothing.
- An exact name match, a catalog item chosen from `Which catalog item do you mean?`, and a saved shortcut's catalog item are still added without a question.
- Several partial matches still ask `Which catalog item do you mean?`, which already names the item.

Out of scope: word-boundary matching (the user chose confirmation instead); the matching rules themselves; `Search catalog`.

No Core Data model version, migration or CloudKit schema change. Siri actions only (`Add item`, `Add grocery by voice`); their parameters are unchanged, and the new question is a runtime confirmation, not a schema change. The Watch app is not affected.

## Capabilities

### Modified Capabilities

- `siri-actions`: a lone partial match asks for confirmation before it is added.

## Impact

`Shopping/App/CatalogAddDialogue.swift`, `Shopping/App/AddGroceryIntent.swift`, `Shopping/App/AddSpokenGroceryIntent.swift`, and their tests.
