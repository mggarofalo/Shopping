## Why

Shopping had no written specification of what the app does today. Rules for store eligibility, carts, checkout, homes and sharing lived only in code, tests and scattered design notes, some of them out of date. Baseline specs give every later OpenSpec change a current contract to modify.

Out of scope: any change to application code, tests, data model or CloudKit schema. Where the code looks wrong, the spec describes what the code does and the suspected bug is reported separately instead. Test-only fixtures, previews, debug switches and diagnostics are not specified.

## What Changes

- Add baseline specs that describe current behaviour, checked against the code and its tests, for 17 capabilities across the iPhone app, the Watch app and Siri actions.
- No behaviour changes. No Core Data model version, migration or CloudKit schema change; older builds on other devices are unaffected.

## Capabilities

### New Capabilities

Shopping:
- `app-shell`: tabs, Settings sections, appearance, app version, the Siri section and toast feedback.
- `household-metadata`: stores, categories and people; names, order, archive, delete-or-archive, category merge with undo, batch actions.
- `store-eligibility`: purchase rules, availability at a store, Only buy here / Can buy here, filter narrowing, store summary text.
- `grocery-needs`: remembered and one-time needs, quantity, urgency, lifecycle and revisions, re-add, remember, remove and undo, duplicate safety.
- `grocery-list`: the Groceries tab, grouping, filters, store picker, sharing a store's list, row actions, the item editor and Recently cleared.
- `catalog`: the Catalog tab, catalog editor, archive and delete, add and remove from list, batch actions, Add to Groceries.
- `category-intelligence`: on-device category suggestions and category fill.
- `personal-cart`: account identity, private cart commands, conflict rules, Already purchased, presence, My cart and saved carts.
- `personal-checkout`: checkout capture and confirm, fulfilment, undo, purchase history and publication to the household.
- `legacy-cart`: the device-local cart before personal carts, Clear carted, and review of old cart entries.
- `siri-actions`: App Shortcuts, quick actions, Add item by voice, the iOS 27 voice add, donations and bounded waits.
- `watch-app`: the watchOS companion's lists, cart edits, checkout, recovery, sync status and account handling.

Homes and sharing:
- `persistence-recovery`: store opening, launch mode, recovery screen, persistent history, sync status text, account changes, drafts.
- `home-lifecycle`: entry screens, home selection and discovery, same-name labels, create, rename, delete, the device-local home, Use iCloud and starter replacement.
- `home-invitations`: share provisioning, named single-use invitations, receiving and accepting invitations.
- `home-membership`: members and roles, removal and cancellation, leaving, rejoining and native access checks.
- `sharing-status`: the Sharing row, notices and Check status.

### Modified Capabilities

None. This is the first set of specs.

## Impact

Only `openspec/specs/` changes. The specs describe the iPhone app (`Shopping`), the Watch app (`ShoppingWatch`) and the Siri actions in `Shopping/App`. They describe locally tested behaviour; live two-account sharing is not yet proven on physical devices.
