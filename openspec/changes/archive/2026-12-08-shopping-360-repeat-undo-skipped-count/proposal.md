## Why

A repeat `Undo this purchase` counts groceries that an earlier undo of the same checkout already restored as "left unchanged". After a partial undo of `Milk` and `Eggs` that restored `Eggs`, a second undo reports `left 2 unchanged` although only `Milk` is left; when every remaining grocery is restored, it reports unchanged groceries that do not exist and uses the notice style instead of success (SHOPPING-360).

## What Changes

- An undo's unchanged count excludes groceries that any undo of the same checkout, earlier or this one, restored. It counts only accepted groceries still not restored.
- The toast's success style follows from the corrected count.

Out of scope: the toast's wording, and which groceries an undo may restore.

No Core Data model version, migration or CloudKit schema change; the stored restore records are unchanged. iPhone only: the Watch's `Recently cleared` restore reports no unchanged count.

## Capabilities

### Modified Capabilities

- `purchase-history`: the undo result toast's unchanged count.

## Impact

`Shopping/Persistence/PersonalCheckoutService.swift` and its tests.
