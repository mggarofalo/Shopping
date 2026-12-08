## Why

The Siri add actions translate only grocery-rule errors into spoken messages. A whitespace-only name, a write refused because the member can only view the Home, a store that failed to open, and an account change caught by the store read all reach Siri as other errors, which Siri reports as a generic failure or with cart wording (`Your account changed. Reopen your cart after account setup.`) that does not fit a Siri add. `Add item` also asks for the name only when none was given at all, so a blank name never gets the question (SHOPPING-355).

## What Changes

- `Add item` treats a blank name like a missing one and asks `What would you like to add?`. A blank answer, or a blank name in `Add grocery by voice`, fails with `Say the name of an item to add, then try again.`
- A write the Home refuses because the member can only view it fails with `You can’t change this Home. Ask the owner for editing access.`
- A store that failed to open fails with `Milk & Bananas couldn’t open your grocery list. Open the app to see what went wrong.`
- An account change caught by a store read fails with `Your Home or account changed. Please start the action again.`, like any other Home or account change.
- Any other store error fails with the existing `Milk & Bananas couldn’t update that item. Open the app to review your grocery list.`

Out of scope: the already-on-list rule after the shopper's own checkout (SHOPPING-356); partial-name matches (SHOPPING-357); questions and refusals that App Intents itself raises (cancel, decline).

No Core Data model version, migration or CloudKit schema change. Siri actions only (`Add item`, `Add grocery by voice`, and the catalog lookups behind `Search catalog`); the parameter and dialog schema is unchanged. The Watch app is not affected.

## Capabilities

### Modified Capabilities

- `siri-actions`: blank names ask again; read-only, store-open and account-change failures have spoken messages.

## Impact

`Shopping/App/ShoppingApplicationRuntime.swift` (`ShoppingActionError`), `Shopping/App/CatalogActionContext.swift`, `Shopping/App/CatalogAddDialogue.swift`, `Shopping/App/AddGroceryIntent.swift`, and their tests.
