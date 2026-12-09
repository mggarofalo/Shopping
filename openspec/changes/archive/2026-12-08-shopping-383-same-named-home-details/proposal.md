## Why

The Homes list tells same-named homes apart with a context such as `Home · Owner` or `Home · Amber Pine`, but Home details, `Leave` and `Delete` used the raw name. With two homes named alike, the details title and `Delete “Home”?` did not say which one, and since SHOPPING-219 an unselected home's details can be opened straight from the list. (SHOPPING-383)

## What Changes

- Home details use the same label as the Homes list when its name needs a context: the navigation title and the `Leave` and `Delete` confirmation titles read, for example, `Delete “Home · Owner”?`.
- Homes with unique names are unchanged, and the saved name and the rename field still use the plain name.

Out of scope: member-removal messages, the device-local Home Settings, and how contexts are chosen.

No Core Data model version, migration or CloudKit schema change. The Watch app and Siri actions are unaffected.

## Capabilities

### Modified Capabilities

- `home-lifecycle`: Home details and its confirmations use the distinct label.

## Impact

`HomeEntrySnapshot.labelledName(_:for:)` and `HomeDetailsView`, which serves both the Homes list and the Settings summary link.
