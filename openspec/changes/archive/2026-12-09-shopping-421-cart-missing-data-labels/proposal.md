## Why

Two cart labels describe the wrong state (SHOPPING-421). `Saved carts` listed every home with any cart edit, so a home where the shopper only added and removed an item showed `Purchase history` and opened to an empty cart. When the household records can't be read, every `Cart item` sheet said `The original request is no longer available.`, although whether the request still exists is unknown.

## What Changes

- `Saved carts` lists only homes whose saved cart has entries or purchase history, the same rule `Carts from other homes` already uses.
- A cart entry read while the household projection is unreadable is marked as of unknown availability; the `Cart item` sheet then omits `The original request is no longer available.` It still cannot be checked out and shows no notices. The flag is not stored, so saved cart records keep their format.

Out of scope: the Watch's `This item is no longer on the household list.` row reason (reported as a finding). No Core Data model version, migration or CloudKit schema change; older builds read the same records.

## Capabilities

### Modified Capabilities

- `saved-carts`: which homes are listed.
- `personal-cart`: the unreadable-projection message.

## Impact

`PersonalCartModels.swift`, `PersonalCartService.swift`, `PersonalCartService+SavedHomeDisplay.swift`, `PersonalCartRecoverySnapshot.swift`, `PersonalCartItemView.swift`, and tests.
