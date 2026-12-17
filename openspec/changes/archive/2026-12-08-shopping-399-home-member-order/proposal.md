## Why

Homes were listed by Core Data object URI and members by CloudKit participant ID (SHOPPING-399), so the order looked random, differed between devices and did not put the owner first.

## What Changes

- The Homes list is ordered by each home's shown title, localized and case-insensitive, with the object URI as tie-break. Discovery's own order is unchanged.
- Home details lists members owner first, then the current user, then by title, with the participant ID as tie-break.

Out of scope: the order of invitations and of the device-only home row, which stays after the account's homes. No Core Data model version, migration or CloudKit schema change. iPhone app only; the Watch and Siri do not list homes or members.

## Capabilities

### Modified Capabilities

- `home-lifecycle`: Homes list order.
- `home-membership`: Members order.

## Impact

`Shopping/App/HomeEntrySnapshot.swift`, `Shopping/Persistence/HomeMembershipSnapshot.swift`, `Shopping/Persistence/ManagedHomeMembershipTransport.swift`, and tests.
