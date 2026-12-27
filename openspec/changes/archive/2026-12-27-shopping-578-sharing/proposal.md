## Why

The user, shown the rewritten app on his phone: "looks good to me. watch app? home sharing". SHOPPING-575 built the sync core in the package; the app does not use it yet. This change wires it into the iPhone app and adds the screens for creating a Home, inviting, joining, the member list, leaving and removing, so the next TestFlight build can put the owner's Home in iCloud and invite a second phone.

His phone already holds his real list, on the device only. The specs were written before that was true and say a phone with no Home shows no list. They also put sync trouble on the list screen, which his later rules on quiet screens argue against.

## What Changes

- **A phone in no Home keeps its list.** The spec said such a phone "SHALL offer no list" and no Home "that lives on one device only". The app has been exactly that since M1. Installing this build changes nothing and sends nothing until the shopper taps Create Home or joins. Settings offers both.
- **Create Home asks for two names:** the Home's, and the name the other members will see for the creator. The spec said only a name.
- **Join also takes a link from the clipboard,** in Settings, for when tapping the link does not open the app.
- **"Which one are you?" is asked at the top of the list,** in place, until answered. No sheet or alert.
- **Sync trouble is stated in Settings,** as one row, and never as an alert. The spec said the list screen.
- **The Restore notice sits at the top of the list.** The spec did not say where.
- **Pull to refresh is offered only for a Home in iCloud.** A list on the phone only has nothing to fetch.
- **What a joiner brings is merged by the owner's rule.** Asked what should happen to items already on a joiner's phone, he said: "merge (deduplicate names and merge store arrays, drop their category)". An item both sides have is one item with the Home's category and the stores of both. The joiner's categories are not added, so an item only the joiner had arrives uncategorized; that second half is the orchestrator's reading of "drop their category".
- **Two unused fields leave the records** before the schema is deployed: when an item was listed and when it was carted. Nothing shows either.

Apart from the join rule, none of these is the user's choice. The first follows the orchestrator's instruction that updating "must change nothing until he taps create". The second, third and fifth are the orchestrator's. The fourth, sixth and seventh are the worker's. All are changeable.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `home-sharing`: `One Home` keeps the phone's list while it is in no Home; `Create a Home` asks for the creator's name; `Join from a link` takes a pasted link and says where the question is asked; `Joining keeps what the phone held` merges stores and drops the joiner's categories.
- `sync`: `Sync trouble is stated plainly` moves to Settings; `Pull to refresh` applies to a Home in iCloud.
- `undo-and-restore`: `Notice when my change was replaced` says where the notice is shown.

## Impact

- `Shopping.xcodeproj`: the app links `ShoppingSync` and gains an entitlements file (iCloud with CloudKit and the container, push, one-time share links) and two Info.plist keys (`CKSharingSupported`, the remote-notification background mode).
- `App/`: the composition root attaches `CloudHome` after the first frame's data is read; an app delegate registers for remote notifications and a scene delegate hands an opened invitation to `CloudHome`; Settings gains the sharing rows; the list gains the notices.
- `Packages/ShoppingKit`: `HomeState` gains one read-only value, `role`; the join rule (`Home.leavingCategoriesBehind`, and the stores of both in `JSONValue.merged`); `Listing.addedAt` and `CartEntry.cartedAt` are removed, with the schema file and its document.
- Debug builds only: a stand-in for iCloud that fixture launches use, because the simulator has no iCloud account.
- The escalation rule: no store, file, log, state machine, record type, package, background job or CI job is added.

## Out of scope

- The Watch app.
- Deploying the CloudKit schema and uploading a build.
- Anything proven against iCloud: no code here has met a server.
