## Why

Under `Urgent only`, category fill added the chosen items as `Normal`, so they vanished from Groceries at once behind an `Added N items` toast (SHOPPING-373). The user decided (2026-12-07, asked "what should category fill do under Urgent only?"): **"Add as Urgent"** — items added while `Urgent only` is on are created Urgent, as `Add to Groceries` already does.

## What Changes

- Category fill opened while Groceries shows `Urgent only` creates its groceries with urgency `Urgent`; otherwise `Normal`, as before.
- `Urgent only` still does not narrow the candidates.

Out of scope: candidate order (SHOPPING-429) and an item already on the list, which is skipped as before.

No Core Data model version, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `category-intelligence`: category fill adds Urgent groceries under `Urgent only`.
