# add-donations Specification

## Purpose

Covers what the app tells iOS about groceries the user adds on its own screens, so Siri can learn which app the user prefers for list requests. The `siri-actions` capability covers adds made through Siri and Shortcuts.

## Requirements

### Requirement: In-app adds are donated
On iOS 27 and later, in builds made with Xcode 27, the app SHALL donate the voice-add action for each grocery the user adds on its own screens: from `Add to Groceries`, from a new grocery in the editor including its suggestions, from category suggestions, and from the Catalog tab. A Catalog tab add in which any item failed SHALL donate nothing. Opening an existing grocery instead of adding one SHALL NOT donate.

#### Scenario: Add from the Add sheet
- **WHEN** the user adds `Milk` from `Add to Groceries`
- **THEN** one voice-add donation names `Milk`

#### Scenario: Add item quick action
- **WHEN** the user adds a grocery in the sheet opened by the `Add item` quick action
- **THEN** that add is donated

#### Scenario: Partly failed batch
- **WHEN** the user adds three items from Catalog and one changed since selection
- **THEN** nothing is donated

### Requirement: Need again on a suggestion is donated
`Need again` on a suggestion in the new grocery editor SHALL donate, even when it only moves that grocery out of the cart.

#### Scenario: Need again from the cart
- **WHEN** a suggested item is in the cart and the user taps its `Need again` button in the new grocery editor
- **THEN** one voice-add donation names that item

### Requirement: What is never donated
Edits to a grocery, cart moves from Groceries, adds made by Siri or Shortcuts, adds made in an `Add to Groceries` sheet or editor opened by an unknown-name handoff, synced changes and Watch changes SHALL NOT be donated.

#### Scenario: Siri add
- **WHEN** the user adds `Milk` through Siri
- **THEN** the app makes no donation for that add

#### Scenario: Handoff editor
- **WHEN** the user saves `Space pears` in the editor Siri opened
- **THEN** the app makes no donation

### Requirement: Donations are minimal and best-effort
A donation SHALL carry only the grocery's name and the home's list. It SHALL run in the background after the add and SHALL never delay or fail it. A failed donation SHALL be logged and SHALL NOT stop the remaining donations. An add for a home that is no longer open SHALL NOT be donated.

#### Scenario: Donation fails
- **WHEN** iOS rejects a donation
- **THEN** the grocery stays on the list and the user sees no error
