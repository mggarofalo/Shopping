## Why

A share with empty or repeated participant IDs, or with other than one owner, was refused with the invitation error `This invitation could not be verified. No replacement invitation was created.`, and its members stayed visible (SHOPPING-420). The share's shape is the problem, not an invitation.

## What Changes

- A refresh that finds such a share fails as unsupported access: Home details reads `This home’s access settings are not supported. Its groceries have been retained.` with `Check again`, and hides members and member actions, as for a share with public permission.

Out of scope: invitation-specific checks, which keep the invitation error. No Core Data model version, migration or CloudKit schema change. iPhone app only.

## Capabilities

### Modified Capabilities

- `home-membership`: a malformed share is refused as unsupported access.

## Impact

`Shopping/Persistence/ManagedHomeMembershipTransport.swift`, `ShoppingTests/HomeSharingApplicationContractTests.swift`.
