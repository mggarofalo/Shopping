## Why

With a quick action or another handoff already waiting in the app, `Add item` and `Add grocery by voice` with an unknown name first ask `No catalog match for <name>. Continue in Milk & Bananas to create it?`, and only after the user continues fail with `Finish or cancel the pending action in Milk & Bananas first.` The question leads nowhere (SHOPPING-430). The repeated-name check already runs before the question; the pending check does not.

## What Changes

- Before asking to continue, both add actions check for a pending request and fail at once with `Finish or cancel the pending action in Milk & Bananas first.` They ask nothing and queue nothing.
- A repeated name for the editor that is queued or open still fails with the repeated-name message, which takes precedence.

Out of scope: the pending-request rules themselves (one request at a time, five-minute expiry), and the copy of either message.

No Core Data model version, migration or CloudKit schema change. Siri actions only; the Watch app is not affected.

## Capabilities

### Modified Capabilities

- `siri-actions`: a pending request fails an unknown-name handoff before Siri asks to continue.

## Impact

`Shopping/App/ShoppingActionRouter.swift` and its tests.
