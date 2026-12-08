## Why

The empty entry screen hid `Invited? Open your invite link.` whenever this device had ever recorded a home deletion or leave. Completed deletion and leave records are kept permanently, so after one deletion, leave or completed starter replacement the hint never came back, even for a user who later needs to join a home by invitation. (SHOPPING-380)

## What Changes

- The empty entry screen always shows `Invited? Open your invite link.`
- Its title still reads `No Homes` after a recorded deletion or leave and `Create a Home` otherwise.

Out of scope: changing how deletion and leave records are kept, and the `Homes` button rules on the empty screen.

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `home-lifecycle`: the invite hint no longer depends on past deletions or leaves.

## Impact

`PersistenceRootView` empty screen.
