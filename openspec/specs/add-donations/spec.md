# add-donations Specification

## Purpose

Covers what the app tells iOS about groceries the user adds on its own screens, so Siri can learn which app the user prefers for list requests. The `siri-actions` capability covers adds made through Siri and Shortcuts.

## Requirements

### Requirement: In-app adds are donated
On iOS 27 and later, in builds made with Xcode 27, the app SHALL donate the voice-add action for each catalog item the user adds to groceries on its own screens: from `Add to Groceries`, from a new grocery in the editor including its suggestions, from category suggestions, and from the Catalog tab.

#### Scenario: Add from the Add sheet
- **WHEN** the user adds `Milk` from `Add to Groceries`
- **THEN** one voice-add donation names `Milk`

#### Scenario: Add item quick action
- **WHEN** the user adds a grocery in the sheet opened by the `Add item` quick action
- **THEN** that add is donated

#### Scenario: Partly failed batch
- **WHEN** the user adds three items from Catalog and one changed since selection
- **THEN** nothing is donated

### Requirement: Which in-app adds are donated
A Catalog tab add SHALL donate the newly added items it can name from the visible rows; items renewed with `Need again` SHALL be donated only when every such item was renewed. An add from the editor or `Add to Groceries` SHALL be donated only once the saved grocery appears on Groceries in the same home and list, with no editor open. Opening an existing grocery instead of adding one SHALL NOT donate.

#### Scenario: Which in-app adds are donated
- **WHEN** the user adds `Eggs` and renews `Milk` with `Need again` from the Catalog tab, and the renewal of `Milk` fails
- **THEN** `Eggs` is donated and `Milk` is not

### Requirement: What is never donated
Edits to a grocery, cart moves anywhere in the app (including `Need again` on a suggestion that was in the cart), one-time groceries, adds made by Siri or Shortcuts, adds made in an `Add to Groceries` sheet or editor opened by an unknown-name handoff, synced changes and Watch changes SHALL NOT be donated.

#### Scenario: Siri add
- **WHEN** the user adds `Milk` through Siri
- **THEN** the app makes no donation for that add

#### Scenario: Handoff editor
- **WHEN** the user saves `Space pears` in the editor Siri opened
- **THEN** the app makes no donation

#### Scenario: Need again from the cart
- **WHEN** a suggested item is in the cart and the user taps its `Need again` button in the new grocery editor
- **THEN** the grocery leaves the cart and the app makes no donation

#### Scenario: One-time grocery
- **WHEN** the user saves `Birthday candles` as a new one-time grocery in the editor
- **THEN** the app makes no donation

### Requirement: Donations are minimal and best-effort
A donation SHALL carry only the grocery's name and the home's list. It SHALL run in the background after the add and SHALL never delay or fail it. A failed donation SHALL be logged and SHALL NOT stop the remaining donations. An add for a home that is no longer open SHALL NOT be donated.

#### Scenario: Donation fails
- **WHEN** iOS rejects a donation
- **THEN** the grocery stays on the list and the user sees no error
