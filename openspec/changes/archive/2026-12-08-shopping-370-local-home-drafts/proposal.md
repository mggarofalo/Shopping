## Why

Editors kept drafts only when the selection had an account home scope, which a device-local home never has, so without iCloud a quit or crash lost an open editor's input. The local `Rename home` sheet had no draft at all, yet its unavailable message said the draft was retained (SHOPPING-370).

The user decided (decisions.md, 2026-12-07): asked whether a device-only Home should have crash-recovery drafts too, they picked "Yes, same everywhere".

## What Changes

- The draft store keys drafts by a namespace. An iCloud home keeps its existing digest; the device-local home uses `local:<household ID>:<list ID>`, the same scope string Siri entity identifiers already use for it.
- Every editor keeps drafts in the device-local home under the SHOPPING-348 rules (crash, quit or home switch only; discarded if the record changed).
- The local `Rename home` sheet keeps a home-name draft, so its message is true.

Out of scope: changing what survives a dismissal (SHOPPING-348).

No Core Data model version, migration or CloudKit schema change; drafts live in this device's preferences. The Watch app and Siri actions have no editors and are unchanged.

## Capabilities

### Modified Capabilities

- `editor-drafts`: the device-local home keeps drafts.
- `device-local-home`: the `Rename home` sheet keeps a draft.
