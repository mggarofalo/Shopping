## Why

Groceries `Undo` after `Remove` and category intelligence's `Create` ran synchronous persistence-writer work on the main actor, so either could freeze the screen while CloudKit mirroring held the writer, against docs/ui-responsiveness.md (SHOPPING-371).

## What Changes

- Toast actions become asynchronous: the toast closes only when the action reports success, and repeated taps on a running action are ignored.
- Groceries `Undo` restores through `BlockingWriterWork`, then refreshes the list and reports failures on the main actor, as other Undo paths do.
- `Create` creates or reuses the category through `BlockingWriterWork` with a pending guard, then rechecks the item name and home before selecting it.

Out of scope: other main-actor writer calls not named in the issue.

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions do not use these paths.

## Capabilities

### Modified Capabilities

- `grocery-list`: Undo runs off the main actor and ignores repeated taps.
- `category-intelligence`: Create runs off the main actor and rechecks the item before selecting.
