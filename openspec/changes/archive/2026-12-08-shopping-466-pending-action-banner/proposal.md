## Why

The waiting banner (`Your requested action is waiting.` with `Cancel`) and the `Couldn’t open action` alert are attached only to the home's tabs. On `Create a Home`, `Loading Homes…`, a home choice or an unavailable home, a pending Siri or quick-action request shows nothing and cannot be cancelled, and a failure alert waits until a home opens, which may never happen (SHOPPING-466).

## What Changes

- The waiting banner, its `Cancel` and the `Couldn’t open action` alert move to the app's root, so they appear on every screen once the stores are open or while they open, including entry, loading and failure screens.
- Delivery itself is unchanged: a request still opens its screen only once a home's tabs are shown and nothing is presented.
- An expired request leaves the banner after 5 minutes even when no home opens.

Out of scope: how Siri waits for a home (SHOPPING-464); request expiry time; the content of the messages.

No Core Data model version, migration or CloudKit schema change. iPhone app only: affects requests from Home Screen quick actions and the Siri `Add item`, `Add grocery by voice` and `Search catalog` handoffs; the Watch app is not affected.

## Capabilities

### Modified Capabilities

- `system-navigation`: the pending-request banner and failure alert are shown on every screen, not only on the tabs.

## Impact

`Shopping/App/ShoppingActionDelivery.swift` (split into a root status modifier and the tab delivery), `Shopping/App/PersistenceRootView.swift`, `Shopping/Views/ContentView.swift`.
