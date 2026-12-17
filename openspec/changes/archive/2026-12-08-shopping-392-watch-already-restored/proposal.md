## Why

When a checkout was restored elsewhere (for example on iPhone) while the Watch's `Restore your cleared items?` confirmation was open, confirming threw a permission error and the Watch said `Household changes are unavailable. Your personal cart is retained.`, wrongly blaming home access (SHOPPING-392).

## What Changes

- A Watch restore of a checkout that the current read shows as already restored, in a home that accepts changes, fails with `This purchase was already restored.`
- A read-only home keeps the existing home-access error.

No Core Data model, migration or CloudKit schema change. The iPhone path is unchanged: it never throws here and saves an empty restore.

## Capabilities

### Modified Capabilities

- `watch-cart`: a stale restore of an already restored checkout says so.
