## 1. Core

- [x] 1.1 `Member` carries `participantID` and `userID`; the Home's name is a record; a cart entry's record name stays within CloudKit's 255 characters
- [x] 1.2 The merge rule (`JSONValue.merged`, `Home.merging`) with tests for each case in the `sync` spec, against a stand-in server that refuses stale saves
- [x] 1.3 Membership: adopt the Home on the device, work out who I am, claim, the member list

## 2. Store

- [x] 2.1 `home.json` holds the sync state and the notices; a change is handed to iCloud only once it is on disk
- [x] 2.2 `HomeState`: create, find, join, invite, remove, leave, claim, refresh, notices, status, with tests against a fake iCloud

## 3. Sync

- [x] 3.1 `Schema`: records to and from `CKRecord`, the schema file generated from the same table
- [x] 3.2 `CloudHome`: the engine, its events, the sharing calls, a log line for each

## 4. Schema for review

- [x] 4.1 `docs/sync-schema.md` and `cloudkit/schema.ckdb`, held to the code by a test

## 5. Checks

- [x] 5.1 Package tests, the timing tests, Debug and Release builds, `openspec validate --all --strict`
