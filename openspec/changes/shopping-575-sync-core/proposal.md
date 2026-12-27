## Why

The user, shown the rewritten app on his phone: "looks good to me. watch app? home sharing". Asked how to get to sync, he chose to build it "Straight into the app" and test through TestFlight (SHOPPING-575). His phone already holds a list, made while the app was on the device only. Building the sync core met six cases the specs did not settle or got wrong. This change settles them, so the tests have a rule to cite.

## What Changes

- **Create a Home keeps the list on the phone.** The spec said a new Home shows an empty list. A phone that already has a list keeps it: creating the Home puts that list in the Home.
- **Joining keeps what the phone held.** A joiner's own items are added to the Home, same names collapsing to one, and their cart comes with them. Nothing on the phone is dropped.
- **Both phones list the same item offline.** One listing is left, and neither shopper's cart reads as already purchased.
- **A deleted item is not brought back by a stale edit to its listing.** It comes back only if the other member renamed it, changed its category, stores or note, or listed it.
- **Only the owner invites.** The spec said "A member SHALL invite". CloudKit lets only a share's owner, or a participant given the administrator role, add participants. The role is new in iOS 26 and untried here, so the app does not use it yet.
- **A different iCloud account** is one more kind of sync trouble that the app states. The data stays and nothing is sent or fetched.

None of the six is the user's choice. The first follows the orchestrator's instruction that "the user's existing local Home must survive". The second follows the orchestrator's "nothing may delete or replace local data unless a spec says so", and should be put to the user before the first shared build, because a joiner's trial items would show up in the household's catalog. The rest are the worker's, and changeable.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `home-sharing`: `Create a Home` no longer promises an empty list; `Invite by name and link` is the owner's; adds `Joining keeps what the phone held`.
- `sync`: `Sync trouble is stated plainly` names a different iCloud account; adds `Listing the same item twice leaves one listing` and `A deleted item is not brought back by a stale edit`.

## Impact

- `Packages/ShoppingKit`: a new target `ShoppingSync`; the merge rule and membership in `ShoppingCore`; the seam in `ShoppingStore`.
- `docs/sync-schema.md` and `cloudkit/schema.ckdb`: the CloudKit schema, for review before it is deployed.
- The escalation rule: the package gains one target, which `docs/design.md` §9 already names. No file, store, log, dependency or job is added. The sync state and the Restore notices are two more fields of `home.json`.

## Out of scope

- The app: entitlements, the screens for creating, inviting, joining and the member list, pull to refresh, the notice. That is the next issue.
- The Watch app.
- Running against iCloud. Nothing here has met a server.
