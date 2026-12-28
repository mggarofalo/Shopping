## Why

The user asked for the Watch app and Home sharing together: "looks good to me. watch app? home sharing" (SHOPPING-579), and named what the cutover needs: "iphone, watch, shortcuts." The Watch screens exist (SHOPPING-576) and the iPhone syncs (SHOPPING-578), but the Watch reads only a file that nothing on a real Watch ever writes, and no TestFlight build carries it. This change gives the Watch the Home and puts the Watch app in the iPhone's build.

## What Changes

- The Watch app syncs by itself, with the same sync core as the iPhone and its own file. Each time it becomes active it looks for the Home its iCloud account owns or has joined, and once it has one it fetches the other members' changes.
- The Watch never asks "Which one are you?". Its cart becomes mine once the Home knows which member this iCloud account is, which the iPhone settles.
- A Watch whose account is no longer in the Home goes back to `Set up on iPhone`.
- The Watch app is embedded in the iPhone app, so one TestFlight build installs both. `scripts/archive.sh` signs the Watch app with its own profile.

The first three are the orchestrator's choices and the worker's, not the user's words.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `watch`: how the Home reaches the Watch and leaves it, who I am on the Watch, and that the Watch app comes with the iPhone app.

## Impact

- `Watch/` (the launch, a root view, the push registration), `Config/` (the Watch's entitlements and Info.plist keys), `Shopping.xcodeproj` (the Watch target links `ShoppingSync` and is embedded in the iPhone target), `scripts/archive.sh`, `AGENTS.md`, `docs/design.md`, `docs/apple-account.md`.
- `Packages/ShoppingKit`: `findHome()` no longer adopts a Home twice when two calls overlap.
- Every iPhone build now also builds the Watch app.
- Adds nothing the escalation rule names.

## Out of scope

- Uploading a build, deploying the CloudKit schema, and anything registered at Apple.
- A way to send the Watch's log.
- Creating a Home, inviting, removing or leaving on the Watch.
- A complication or a Smart Stack widget.
