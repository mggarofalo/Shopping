## Why

With personal carts set up, removing `Milk` (A), adding `Milk` (B), removing B and then restoring A reported `Restored 1 item`, but A stayed hidden: B's demand record names A as replaced, and a replaced need counts as fulfilled for good (SHOPPING-470).

## What Changes

- Restoring a removal or clear (Groceries `Undo` and `Recently cleared`) skips a need that already counts as fulfilled under the household rule, which includes a need replaced by a newer occurrence. The skip is reported with the existing `Nothing restored…` or `skipped` copy, as for any grocery changed or replaced since.
- Replacement lineage is unchanged: ADR 0002 relies on it so that a stale restore on another device cannot bring an old request back beside a newer one.

Out of scope: reviving a replaced need on request, and the legacy (pre-personal-cart) path, where no demand records exist.

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions do not restore removals and are unchanged.

## Capabilities

### Modified Capabilities

- `grocery-needs`: a replaced need is skipped by a restore instead of being reported restored and staying hidden.
