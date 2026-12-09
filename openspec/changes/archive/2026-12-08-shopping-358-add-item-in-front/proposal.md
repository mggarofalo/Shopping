## Why

The prompted `Add item` action always asks `No catalog match for <name>. Continue in Milk & Bananas to create it?` for an unknown name, even when the app is already in front. Asking to continue from the foreground stalled the iOS 27 voice add in system execution (SHOPPING-258), which is why `Add grocery by voice` queues the editor directly in that case; `Add item` uses the same request and can stall the same way (SHOPPING-358).

## What Changes

- When the app is already in front, `Add item` queues the `New catalog item` editor for an unknown name directly, without asking to continue, as `Add grocery by voice` does. Its reply is unchanged: `Review <name> in the app, then save and add it.`
- When the app is not in front, `Add item` still asks to continue first; declining queues nothing.
- With another request pending and the app in front, `Add item` fails at once with `Finish or cancel the pending action in Milk & Bananas first.`

Out of scope: proving the stall or its absence by voice on a physical iPhone, which stays with SHOPPING-225; `Add grocery by voice`, which already behaves this way.

No Core Data model version, migration or CloudKit schema change. Siri actions only (`Add item`); its parameters and dialog strings are unchanged. The Watch app is not affected.

## Capabilities

### Modified Capabilities

- `siri-actions`: `Add item` no longer asks to continue when the app is already in front.

## Impact

`Shopping/App/AddGroceryIntent.swift` and `ShoppingTests/CatalogActionTests.swift`.
