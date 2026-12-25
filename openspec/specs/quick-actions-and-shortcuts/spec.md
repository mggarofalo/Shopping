# quick-actions-and-shortcuts Specification

## Purpose

Covers the ways into the iPhone app from outside it: two Home Screen quick actions and two actions in the Shortcuts app. Each one opens the app at the right place. The app does not parse spoken items and makes no category suggestions.

## Requirements

### Requirement: Home Screen quick actions
Pressing and holding the app icon SHALL offer two quick actions, `Add item` and `Search catalog`.

#### Scenario: Two actions
- **WHEN** I press and hold the app icon
- **THEN** the menu lists `Add item` and `Search catalog`

### Requirement: Add item opens the add field
`Add item`, from the quick action or from Shortcuts, SHALL open the app on the list with the add field focused and the keyboard up, whether the app was running or not. It SHALL NOT add anything by itself.

#### Scenario: From a cold start
- **WHEN** the app is not running and I choose `Add item`
- **THEN** the app opens on the list with the cursor in the add field and nothing has been added

#### Scenario: From another screen
- **WHEN** the app is open on Settings and I choose `Add item`
- **THEN** the app shows the list with the add field focused

### Requirement: Search catalog opens catalog search
`Search catalog`, from the quick action or from Shortcuts, SHALL open the app on the catalog with its search field focused and the keyboard up.

#### Scenario: Search
- **WHEN** I choose `Search catalog`
- **THEN** the app shows the catalog with the cursor in its search field

### Requirement: Shortcuts actions
The Shortcuts app SHALL list exactly two actions for this app, `Add item` and `Search catalog`, each usable in a shortcut without any setup in the app.

#### Scenario: Listed in Shortcuts
- **WHEN** I open the Shortcuts app and look at this app's actions
- **THEN** I see `Add item` and `Search catalog` and no others

### Requirement: No spoken items
Neither action SHALL accept or interpret a spoken or typed item. A Siri phrase that runs an action SHALL do only what the action does: open the app at the add field or the catalog search.

#### Scenario: Siri phrase
- **WHEN** I say the phrase for `Add item` followed by `milk`
- **THEN** at most the app opens at the add field, and `milk` has not been added

### Requirement: No Home yet
With no Home, either action SHALL open the app on its create-or-join screen.

#### Scenario: Before setup
- **WHEN** I have no Home and choose `Add item`
- **THEN** the app opens offering to create or join a Home
