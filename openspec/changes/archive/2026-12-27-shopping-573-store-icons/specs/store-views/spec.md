## ADDED Requirements

### Requirement: Store needs in words for VoiceOver
VoiceOver SHALL read a store's figures in words after its name: `<n> only here` and `<n> here or elsewhere`.

#### Scenario: VoiceOver
- **WHEN** `Costco` shows `● 1` and `○ 1` and VoiceOver reads its row
- **THEN** it reads `Costco, 1 only here, 1 here or elsewhere`

## MODIFIED Requirements

### Requirement: Store needs in the store picker
Each store in the store picker of the list and In my cart SHALL show, under its name and without words, how many items still to buy name it: those that name it and no other store as a filled circle and their number (`● 3`), and those that name it and at least one other store as a hollow circle and their number (`○ 1`), both on one line. A figure of zero SHALL be left out. An `Any store` item SHALL count at no store. A store that no item still to buy names SHALL show its name alone.

#### Scenario: Only here
- **WHEN** `Paper towels` is on the list, restricted to `Costco`, and in nobody's cart
- **THEN** `Costco` shows `● 1`

#### Scenario: Here or elsewhere
- **WHEN** `Coffee` is on the list, restricted to `Costco` and `Trader Joe's`, and in nobody's cart
- **THEN** `Costco` and `Trader Joe's` each show `○ 1`

#### Scenario: Both figures
- **WHEN** `Paper towels` (`Costco`) and `Coffee` (`Costco` and `Trader Joe's`) are still to buy
- **THEN** `Costco` shows `● 1` and `○ 1` on one line

#### Scenario: Any store
- **WHEN** `Milk` is on the list and is `Any store`
- **THEN** no store shows a figure for it

#### Scenario: Nothing to buy there
- **WHEN** no item still to buy names `Target`
- **THEN** `Target` shows its name alone

### Requirement: Store needs count what is still to buy
An item SHALL count toward a store's figures only while it is on the list and in nobody's cart. A cart entry showing the Already purchased notice SHALL NOT keep an item from counting. A store the app cannot find SHALL NOT be counted as another store. The figures SHALL NOT depend on the selected store, the search text or the category filter, and the stores SHALL keep their Settings order.

#### Scenario: In my cart
- **WHEN** `Fish` is restricted to `Whole Foods` and I add it to my cart
- **THEN** `Whole Foods` no longer counts `Fish`

#### Scenario: In another member's cart
- **WHEN** `Fish` is restricted to `Whole Foods` and is in Alex's cart
- **THEN** `Whole Foods` does not count `Fish`

#### Scenario: Listed again after a checkout
- **WHEN** `Fish` is in my cart, Alex checks `Fish` out and lists it again
- **THEN** `Whole Foods` counts `Fish`

#### Scenario: A missing store
- **WHEN** `Coffee` is restricted to `Costco` and a store that cannot be found
- **THEN** `Costco` counts `Coffee` as only here

#### Scenario: Search and filters
- **WHEN** `Costco` shows `● 1` and I select `Whole Foods`, search for `Milk` or set the category filter
- **THEN** `Costco` still shows `● 1`
