## Why

`Use iCloud` journals a copy of the local home before switching to account mode, and applies it when the account store opens. If the app stopped before the copy was applied (for example it was killed before the switch), and the user then edited the local home and tapped `Use iCloud` again, the journal returned the first capture and the new capture was discarded. The iCloud home was created without the edits, with nothing to say so. (SHOPPING-353)

## What Changes

- A journalled copy that has not yet been bound to an account store has written nothing, so a new `Use iCloud` replaces its captured content with the fresh capture, keeping the same copy identity.
- A copy already bound to an account store may have been saved there, so it still finishes with its first capture; re-capturing it could create a second home.

Out of scope: In cart status in the copy (SHOPPING-367), telling the user when a bound copy finishes with older content, and the copy failure message (SHOPPING-468).

No Core Data model version, migration or CloudKit schema change; the conversion journal's JSON format is unchanged. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `device-local-home`: a resumed `Use iCloud` copies the current local home unless the earlier copy may already be saved.

## Impact

`RetainedHomeConversionJournal.begin`.
