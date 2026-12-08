## Why

A checkout in which every capture was skipped appeared in My purchases as a dated section with no rows and an `Undo this purchase` button that could never finish: each tap saved another empty undo and the section never became `Purchase undone`. The Watch listed it in `Recently cleared` as `0 purchased` (SHOPPING-361).

The user chose "Don't record it" (decisions, 2026-12-07): it is not saved to My purchases; the shopper just sees what was skipped.

## What Changes

- My purchases and the Watch's `Recently cleared` leave out a checkout that accepted nothing. The result toast (iPhone) and result sheet (Watch) still say what was skipped.
- The private checkout intent is still saved, as ADR 0002 requires ("Empty valid set produces a persisted no-op result"), so a retried operation replays the same outcome; only the history listing changes.

Out of scope: held-checkout copy (SHOPPING-365).

No Core Data model version, migration or CloudKit schema change. Affects the iPhone and the Watch; Siri is unaffected.

## Capabilities

### Modified Capabilities

- `purchase-history`: a checkout that accepted nothing is not listed.
- `watch-cart`: such a checkout is not added to `Recently cleared`.
