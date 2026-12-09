## Why

The invitation page inserted a `Checking members…` progress row whenever members were read in the background, so a row appeared and disappeared during routine refresh (SHOPPING-418). The design (docs/design/home-sharing-interactions.md, SHOPPING-212) says routine member refresh is silent, and Home details already follows it.

## What Changes

- The invitation page no longer shows a progress row while members are read. Command progress, failures and `Check again` are unchanged.

Out of scope: Home details, pull-to-refresh and command progress. No Core Data model version, migration or CloudKit schema change. iPhone app only.

## Capabilities

### Modified Capabilities

- `home-invitations`: background member reads are silent on the invitation page.

## Impact

`Shopping/Views/HomeInvitationDetailView.swift`.
