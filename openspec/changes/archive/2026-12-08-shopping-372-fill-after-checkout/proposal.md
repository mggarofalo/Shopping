## Why

Category fill treated any unarchived grocery as still on the list. Personal checkout fulfils groceries without archiving them, so with personal carts a bought item was never suggested again in `Suggest saved items for <category>`, although `Add to Groceries` and the grocery editor already offered it (SHOPPING-372).

## What Changes

- Category fill decides whether an item is still on the list with the same rule as `Add to Groceries` and the grocery editor: with personal carts, the shopper's outstanding groceries; otherwise unarchived groceries. That rule now lives in one place, `GroceryRowScope.isOutstanding`.

Out of scope: the order of candidates (SHOPPING-429) and adding under `Urgent only` (SHOPPING-373).

No Core Data model version, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `category-intelligence`: a checked-out item is offered again by category fill.
