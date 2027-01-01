# quick-actions-and-shortcuts Specification

## Purpose

Covers the ways into the iPhone app from outside it: two Home Screen quick actions and two actions in the Shortcuts app. The quick actions and `Search catalog` open the app at the right place; `Add item` in Shortcuts adds a named item without opening it. The app does not work out items from what was said and makes no category suggestions.

## Requirements

### Requirement: Home Screen quick actions
Pressing and holding the app icon SHALL offer two quick actions, `Add item` and `Search catalog`.

#### Scenario: Two actions
- **WHEN** I press and hold the app icon
- **THEN** the menu lists `Add item` and `Search catalog`

### Requirement: Add item opens the add field
The `Add item` quick action SHALL open the app on the list with the add field focused and the keyboard up, whether the app was running or not. It SHALL NOT add anything by itself, and SHALL NOT present anything.

#### Scenario: From a cold start
- **WHEN** the app is not running and I choose `Add item` from the app icon
- **THEN** the app opens on the list with the cursor in the add field and nothing has been added

#### Scenario: From another screen
- **WHEN** the app is open on Settings and I choose `Add item` from the app icon
- **THEN** the app shows the list with the add field focused

#### Scenario: From In my cart
- **WHEN** the app was left showing In my cart and I choose `Add item` from the app icon
- **THEN** the app shows the list, not the cart, with the add field focused

### Requirement: Search catalog opens catalog search
`Search catalog`, from the quick action or from Shortcuts with no text, SHALL open the app on the catalog with its search field focused and the keyboard up. From Shortcuts with text, it SHALL open the app on the catalog with that text in the search field and only the matching items showing. It SHALL NOT present anything.

#### Scenario: Search
- **WHEN** I choose `Search catalog` from the app icon
- **THEN** the app shows the catalog with the cursor in its search field

#### Scenario: Search with text
- **WHEN** a shortcut runs `Search catalog` with the text `but`
- **THEN** the app shows the catalog with `but` in its search field, `Butter` showing and `Milk` not

### Requirement: Shortcuts actions
The Shortcuts app SHALL list exactly two actions for this app, `Add item` and `Search catalog`, each usable in a shortcut without any setup in the app. `Add item` SHALL take one value, the item's name. `Search catalog` SHALL take one optional value, the text to search for. Both SHALL also be offered by the system as ready-made shortcuts, in Shortcuts and in Spotlight.

#### Scenario: Listed in Shortcuts
- **WHEN** I open the Shortcuts app and look at this app's actions
- **THEN** I see `Add item` and `Search catalog` and no others

#### Scenario: No setup
- **WHEN** I have installed the app and never made a shortcut
- **THEN** Shortcuts already shows `Add item` and `Search catalog` under the app's name

### Requirement: Add item from Shortcuts adds by name
The `Add item` Shortcuts action SHALL put the named item on the list without opening the app, exactly as typing that name in the add field and pressing Return does: a catalog item with that name is listed, and a name the catalog lacks becomes a new catalog item and is listed. The change SHALL be saved, SHALL reach the other members as any change does, and SHALL show in the app without a relaunch. The action SHALL answer with what happened in a few words.

#### Scenario: A catalog item
- **WHEN** `Butter` is in the catalog and off the list, and a shortcut runs `Add item` with `butter`
- **THEN** `Butter` is on the list, the catalog has no second item, and the answer is `Added Butter`

#### Scenario: A new name
- **WHEN** the catalog has no `Zucchini bread` and a shortcut runs `Add item` with `Zucchini bread`
- **THEN** `Zucchini bread` is in the catalog and on the list, uncategorized and for any store, and the answer is `Added Zucchini bread`

#### Scenario: Already on the list
- **WHEN** `Milk` is on the list and a shortcut runs `Add item` with `Milk`
- **THEN** nothing changes and the answer is `Milk is already on the list`

#### Scenario: Already in my cart
- **WHEN** `Milk` is in my cart and a shortcut runs `Add item` with `Milk`
- **THEN** nothing changes and the answer is `Milk is already in my cart`

#### Scenario: The app is open
- **WHEN** the app is showing the list and a shortcut runs `Add item` with `Eggs`
- **THEN** `Eggs` is on the list in the app without my doing anything

#### Scenario: The app stays closed
- **WHEN** the app is not on screen and a shortcut runs `Add item` with `Eggs`
- **THEN** the app does not come to the front

#### Scenario: No name
- **WHEN** a shortcut runs `Add item` with a name that is empty or only spaces
- **THEN** nothing is added and the shortcut stops with `Enter a name.`

### Requirement: Names are used whole
The app SHALL NOT interpret an item's name, whether it was typed or spoken: the text the system hands to `Add item` SHALL be one item's name, with no splitting into several items, no quantity read out of it and no category suggested. A spoken phrase for an action SHALL name the action only.

#### Scenario: Several things said at once
- **WHEN** `Add item` is run with `2 milk and eggs`
- **THEN** one item named `2 milk and eggs` is on the list
