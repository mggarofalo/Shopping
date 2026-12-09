## Why

Sharing status could show `Invitation needs attention` with no message and no `Open invitation` button (SHOPPING-489). The notice's state and its button read different data: the state counted import problems of invitations no longer listed, and failed joins the user had asked to dismiss, while the button opened only an invitation not being dismissed. The user saw a problem and had no way forward.

## What Changes

- The invitation notice's state is read from the listed invitations only: an import problem for an invitation no longer listed raises nothing.
- `Open invitation` opens the first listed invitation that needs attention (a failed join or an import problem), else the first not being dismissed. A failed join the user asked to dismiss, which stays listed, is now reachable from the notice.
- An inbox problem with no listed invitation keeps its message and has no button, as before; every other attention notice has `Open invitation`.

Out of scope: the inbox problem copy, the Homes list and the invitation screen. No Core Data model version, migration or CloudKit schema change. iPhone app only; the Watch and Siri do not show this notice.

## Capabilities

### Modified Capabilities

- `sharing-status`: invitation notice state and `Open invitation` target come from the listed invitations.

## Impact

`Shopping/App/HomeEntrySnapshot.swift`, `Shopping/App/PersistenceBootstrap.swift`, `Shopping/Views/HomeSharingStatusView.swift`, `ShoppingTests/ActiveHomeCoordinatorTests.swift`.
