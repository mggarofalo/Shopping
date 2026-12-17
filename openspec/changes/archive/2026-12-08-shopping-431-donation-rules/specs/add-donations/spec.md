## MODIFIED Requirements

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

## REMOVED Requirements

### Requirement: Need again on a suggestion is donated
**Reason**: Moving a grocery out of the cart is not an add; it is now covered by "What is never donated".
**Migration**: None. `Need again` on a suggestion that is not on the list still adds it and is donated as an add from the editor.
