## Why

He asked: "why aren't my list and catalog syncing to my ipad?" Only the Watch app looks for the Home an iCloud account already has. The iPhone app, which is also the app on an iPad, starts every new device on a list of its own and offers `Create Home` and `Join with a link`, so a second device of someone already in a Home never shows that Home. Told the cause, he said: "fix and add ipad layout support". The layout is SHOPPING-584; this is the fix.

## What Changes

- **A device in no Home looks for mine.** At launch and at each return to the foreground, the app looks for the Home my iCloud account owns or has joined and brings the device into it, with nothing for me to do. The list on the device shows at once and the Home's rows arrive in it; nothing is presented, and a device that is signed out or offline says nothing and looks again next time.
- **What the device held is added as a joiner's is.** Items, stores, categories and people typed on the device before the Home was found go into the Home by the rule he gave for a joining phone: "when merging items use the target category and ignore the source category. new categories can be added (but with a warning)". The same one notice names the categories that were added.
- **I am the member I already am.** The device does not ask `Which one are you?` when my account is already a member.
- **`Create Home` never makes a second Home.** On a device whose account already has a Home, creating brings the device into that Home, and what the device held is added the same way. Before this change it also went into the existing Home, but sent everything the device held before fetching the Home, so its new categories were not placed after the Home's and no notice named them.

When to look, that nothing is said on failure, and that the device's own list is merged and not replaced are the orchestrator's choices, and changeable.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `home-sharing`: `One Home` no longer says nothing is sent until the shopper creates or joins; four new requirements say that a device finds the Home its account is in, keeps what it held, does so silently, and that creating never makes a second Home.

## Impact

- `Packages/ShoppingKit`: `HomeCloud.locate(creating:)` becomes `locate()` and `create()`, so `HomeState` knows whether the Home was there before. Any Home that was there is adopted with the hold on sends a link-joiner already has (`SyncState.joining`). `HomeState.refresh()` looks for the Home while the device has none.
- `App/Sharing/Invitations.swift` looks once iCloud is attached; `App/RootView.swift` already refreshes on return. `Watch/WatchRootView.swift` calls the same `refresh()`.
- `App/Sharing/FixtureCloud.swift` gains a mode in which the account already has a Home, for one UI test.
- A launch of the iPhone app without a fixture now reaches iCloud, so, like the Watch app, it needs a build with the iCloud entitlement.
- The escalation rule: no store, file, log, record type, package, background job or CI job is added.

## Out of scope

- The iPad layout (SHOPPING-584).
- Choosing between Homes when an account owns one and has joined another: the app still takes the one it owns.
- Telling the other members, or the Watch, that a device was added.
