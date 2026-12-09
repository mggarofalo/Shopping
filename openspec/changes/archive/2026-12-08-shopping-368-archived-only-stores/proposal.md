## Why

After Costco was archived, saving any change to a grocery or catalog item restricted only to Costco failed with `scopeChanged`, and the editors said the item or household had changed and to reopen it, which does not help. A one-time save also reported a deleted store as `scopeChanged` while a remembered save reported `storeNotFound` (SHOPPING-368).

## What Changes

- One shared check decides whether a rule with no active store may be saved: it may when it equals the saved rule unchanged, as archived categories and people already may. Edits to quantity, notes, urgency or name of a Costco-only item then save, and the item stays restricted to Costco.
- Changing a rule to only archived stores, or naming a deleted store, fails with `storeNotFound` on every save path, which the editors show as the store-unavailable message that matches the picker's hint.

Out of scope: disabling Save for an archived-only rule, and the picker hint, which still nudges toward an active store.

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions do not save purchase rules and are unchanged.

## Capabilities

### Modified Capabilities

- `store-eligibility`: unchanged archived-only rules save; other unusable rules fail with `storeNotFound`.
- `grocery-item-editor`, `catalog-editor`: the editors show the store-unavailable message for those failures.
- `need-identity-safety`: a missing store on a one-time save is `storeNotFound`, not `scopeChanged`.
