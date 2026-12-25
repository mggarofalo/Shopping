# responsiveness Specification

## Purpose

Covers how fast the app must feel, as budgets for the three flows that were slow in the old app (adding a new item, getting the keyboard, cold launch) and as rules every screen follows. Budgets are measured on the user's iPhone with a Release build and the household's imported data; automated tests check the same measurements with looser bounds.

## Requirements

### Requirement: Adding a new item
Adding an item that is not in the catalog SHALL present no sheet, alert or other screen and SHALL raise the keyboard at most once. The new row SHALL be visible on the list within 100 ms of pressing Return.

#### Scenario: New item budget
- **WHEN** I tap the add field, type a name that is not in the catalog and press Return
- **THEN** the row is on the list within 100 ms of Return, the keyboard rose once, and nothing was presented over the list

### Requirement: Keyboard after tapping the add field
The keyboard SHALL begin to appear within 100 ms of tapping the add field, whatever the size of the catalog. Catalog matches MAY fill in afterwards.

#### Scenario: Large catalog
- **WHEN** the catalog holds 500 items and I tap the add field
- **THEN** the keyboard begins to appear within 100 ms

### Requirement: Cold launch
On a cold launch with a Home already on the device, the list's rows SHALL be on screen within 400 ms of the process starting, before any network response. Changes that arrive afterwards SHALL update the rows in place.

#### Scenario: Launch in airplane mode
- **WHEN** I cold-launch the app with no connection
- **THEN** my list's rows are on screen within 400 ms

#### Scenario: No loading screen
- **WHEN** I cold-launch the app with a Home already on the device
- **THEN** no spinner or `Loading` screen is shown before the rows

### Requirement: One presentation per action
A single user action SHALL cause at most one sheet, alert, popover or pushed screen. Dismissing one SHALL NOT present another.

#### Scenario: Editing an item
- **WHEN** I open a listed item's editor, change it and save
- **THEN** one sheet opened and closed, and nothing else was presented

### Requirement: Changes show at once
Every change the shopper makes SHALL be visible in the next frame on the device where it was made, without waiting for storage or the network. A row already on screen SHALL NOT be replaced by a spinner or placeholder.

#### Scenario: Cart while offline
- **WHEN** I cart `Milk` with no connection
- **THEN** `Milk` moves to my cart immediately

### Requirement: No waiting built in
The app SHALL NOT delay focus, chain animations one after another, or insert a pause before acting on input.

#### Scenario: Focus with the tap
- **WHEN** I tap a text field in any editor
- **THEN** the field has focus in the same interaction, with no visible intermediate state

### Requirement: Speed does not depend on past use
The three budgets SHALL hold however many checkouts the household has made.

#### Scenario: After a year of shopping
- **WHEN** the household has checked out several thousand items over time and the catalog and list are the same size as before
- **THEN** launch, keyboard and add times are within the same budgets
