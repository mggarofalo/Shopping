## Why

The same action and the same requirement read differently depending on the screen: the People batch-delete dialog confirmed with `Confirm` where Stores says `Delete`, and the iOS 18 requirement for inviting was written four ways (SHOPPING-403).

## What Changes

- The People batch-delete dialog confirms with `Delete`.
- Home details, the invitation page, the older-invitation alert and the membership error all say `Inviting someone requires iOS 18 or later.`, from one shared sentence.

No Core Data model, migration or CloudKit schema change. Watch and Siri are unchanged.

## Capabilities

### Modified Capabilities

- `metadata-management`: People batch delete confirms with `Delete`.
- `home-invitations`: one iOS 18 sentence on the invitation page and alert.
- `home-membership`: the unsupported-version error uses the same sentence.
