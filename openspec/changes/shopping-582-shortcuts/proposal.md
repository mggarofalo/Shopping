## Why

Asked what the switch from the old app needs, the owner said: "iphone, watch, shortcuts. category suggestions aren't great and siri is bad." Asked whether the switch should wait for Shortcuts, which were not built, he chose: "Build Shortcuts first". This is that work: the last feature before the new app replaces the old one.

The spec written from the approved design has both Shortcuts actions only open the app. An action that only opens the app cannot be a step in a shortcut or an automation, which is what a Shortcuts action is for.

## What Changes

- **`Add item` in Shortcuts takes the item's name and adds it without opening the app.** It does what typing the name in the add field and pressing Return does, and answers in a few words: `Added Milk`, `Milk is already on the list`, `Milk is already in my cart`. **BREAKING** against the spec, which said the action opens the add field and adds nothing.
- **`Search catalog` in Shortcuts takes optional text** and opens the app on the catalog with that search applied. With no text it opens the catalog's search field, as the quick action does.
- **Both actions are offered in Shortcuts and Spotlight with no setup,** each with spoken phrases. A phrase names the action and nothing else; an item's name is asked for by the system and used whole.
- **The two Home Screen quick actions are built** as the spec has them: `Add item` opens the list with the cursor in the add field, `Search catalog` opens the catalog with the cursor in its search field.
- **`No Home yet` is removed.** Since sync went straight into the app, the iPhone always has a list, on the device until a Home is made or joined, so there is no create-or-join screen to open.

All of this is the orchestrator's choice and changeable, except the worker's: `Search catalog`'s text is optional; the quick actions stay the two the spec and the old app have, where the orchestrator proposed `Add item` and `My cart` not knowing the spec named them; and what `No spoken items` becomes. The owner asked for Shortcuts and chose none of the details.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `quick-actions-and-shortcuts`: the two Shortcuts actions take text and `Add item` works without opening the app; `No spoken items` becomes `Names are used whole`; `No Home yet` goes.

## Impact

- `App/Shortcuts/` (new: the two intents and their provider), `App/Navigation.swift` (new: which tab and screen the app shows, so something outside a view can set it), `App/RootView.swift`, `App/Groceries/AddBar.swift`, `App/Shared/AddField.swift`, `App/Catalog/CatalogView.swift`, `App/Sharing/AppDelegate.swift`, `Config/App-Info.plist`.
- `Packages/ShoppingKit`: `HomeState.add(name:)`, which the add field and the action both call.
- The escalation rule: nothing is added. The action runs in the app's own process, which the system starts in the background when the app is not running, so it uses the same `HomeState`, the same `home.json` and the same sync state as the screens.

## Out of scope

- Quantity, store, category, person or one-time parameters on `Add item`.
- Splitting what was said into several items, reading a quantity out of it, or suggesting a category.
- Shortcuts actions or quick actions on the Watch.
- A widget, a Control Center control, or an action that reads the list.
