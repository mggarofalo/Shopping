## Why

The voice-add list resolves `my shopping list` and `the shopping list`, but not `my grocery list` or `the grocery list`, the forms that match the app's own `Grocery List` name (SHOPPING-432). Siri does not always strip the article or possessive before it asks the app, so "add bread to my grocery list" can resolve to no list.

## What Changes

- `my grocery list` and `the grocery list` resolve to the open home's `Grocery List`, like their shopping-list forms.

Out of scope: other list names, and the App Shortcut phrases (`Add to my grocery list in <app>` already exists).

No Core Data model version, migration or CloudKit schema change. Siri only (`Add grocery by voice` list entity); the Watch app is not affected.

## Capabilities

### Modified Capabilities

- `siri-actions`: two more spoken list names resolve to the grocery list.

## Impact

`Shopping/App/GroceryListEntity.swift` and its tests.
