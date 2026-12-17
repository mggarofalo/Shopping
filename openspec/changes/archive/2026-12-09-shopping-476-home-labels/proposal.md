## Why

Several Home labels described the wrong action or role (SHOPPING-476): `Open iCloud Homes` showed `Copying home…` while nothing was copied; `Check invitation` and `Retry sharing preparation` showed `Creating invitation…`, and preparing a cancellation showed `Checking invitation…`; leaving while an earlier leave of the same home was unfinished said `Finish leaving this home before joining it again.`; the viewer's own member row took its role from share permission alone, so it could read `Contributor` with read-only access; and the member menu said `Remove contributor` for a read-only member.

## What Changes

- `Open iCloud Homes` shows `Opening iCloud Homes…`; copying still shows `Copying home…`.
- On an invitation page, `Check invitation` shows `Checking invitation…`, `Retry sharing preparation` shows `Preparing sharing…`, and preparing a cancellation shows `Preparing to cancel…`.
- A leave refused for an unfinished earlier leave says `An earlier leave of this home is unfinished. Finish it from Homes first.` The join refusal is unchanged.
- The viewer's own member row takes its role from the viewer's access.
- The member menu says `Remove member`.

Out of scope: the Home details `Continue invitation` and `Retry sharing preparation` commands, which keep `Creating invitation…`. No Core Data model version, migration or CloudKit schema change. iPhone app only; the Watch shows the join refusal, which is unchanged.

## Capabilities

### Modified Capabilities

- `device-local-home`: Open iCloud Homes progress label.
- `home-invitations`: invitation-page progress labels.
- `home-membership`: own role, member menu label, leave refusal copy.

## Impact

`Shopping/Views/LocalHomeSettingsView.swift`, `Shopping/App/HomeActivity.swift`, `Shopping/App/HomeNamedInvitationsModel.swift`, `Shopping/Persistence/HomeJoinGate.swift`, `Shopping/Persistence/ManagedHomeLeaveTransport.swift`, `Shopping/Persistence/ManagedHomeMembershipTransport.swift`, `Shopping/Views/HomeDetailsView.swift`, and tests.
