## Why

Joining hides the app's own reasons. An acceptance failure that is not an iCloud error always reads `The invitation could not be completed. Check your iCloud account and try again.`, so a member rejoining before their leave finishes, or an invitation for the wrong account, gets iCloud advice. While a home loads, every failure reads `Couldn’t Load Home` / `Check your connection and try again.`, including the join gate's refusals. Separately, the inbox's own problem sentences are stored but never shown: Sharing status says only `Invitation needs attention` (SHOPPING-386).

## What Changes

- An acceptance failure from the app (not an iCloud error) shows the app's own message, for example `Finish leaving this home before joining it again. Your personal cart and history are retained.`. Errors with no message keep the generic text.
- A loading failure stores the app's own message the same way, and `Couldn’t Load Home` shows the stored text. An iCloud or unexplained failure keeps `Check your connection and try again.`.
- Sharing status's `Invitation needs attention` notice shows the inbox's problem sentence when there is one.

Out of scope: which errors occur, the iCloud error texts, and the notice's actions.

No Core Data model version, migration or CloudKit schema change. iPhone only; the Watch and Siri actions do not join homes.

## Capabilities

### Modified Capabilities

- `home-invitations`: acceptance and loading failures show the app's own reason.
- `sharing-status`: the invitation notice shows the inbox's problem.

## Impact

`Shopping/App/HomeInvitationController.swift`, `Shopping/Views/HomeInvitationsView.swift`, `Shopping/App/HomeSharingStatus.swift`, `Shopping/App/HomeSharingActivity.swift`, `Shopping/App/PersistenceBootstrap.swift`, and their tests.
