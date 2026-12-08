## Why

On a cold launch through Siri, the stores can open before home discovery has finished. The app then shows `Loading Homes…`, but Siri treats the missing home as final and replies at once `Open Milk & Bananas and choose an available Home, then try again.`, although the home would open a moment later (SHOPPING-464).

## What Changes

- While the stores are open and the app is still loading homes (`Loading Homes…`: discovery not finished, first-account resolution running, or a selected home not yet mounted), Siri and Shortcuts keep waiting within the existing 15-second bound and continue once a home opens.
- If the wait runs out, they fail with the existing `Your Home is still opening. Open Milk & Bananas and try again.`
- Once loading ends without an open home (`Create a Home`, a home choice, an unavailable home or account, or a failed discovery), they still fail at once with `Open Milk & Bananas and choose an available Home, then try again.`

Out of scope: the waiting banner and Cancel for pending quick actions before a home opens (SHOPPING-466); any change to the 15-second or 10-second limits.

No Core Data model version, migration or CloudKit schema change. Siri actions and Shortcuts only (`Add item`, `Add grocery by voice`, `Search catalog`, `Open grocery list` readiness); the Watch app is not affected.

## Capabilities

### Modified Capabilities

- `siri-actions`: the wait for the home covers home discovery, not only the store open.

## Impact

`Shopping/App/ShoppingApplicationRuntime.swift`, `Shopping/App/HomeEntrySnapshot.swift`, and their tests.
