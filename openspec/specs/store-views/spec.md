# store-views Specification

## Purpose

Covers which items a selected store shows, how search and filters narrow that, and the store summary that ends each row. Purchase rules say where the household chooses to buy an item; they are not retailer inventory. Setting an item's rules is in `catalog`.

## Requirements

### Requirement: Store eligibility
With a store selected, the list and In my cart SHALL show an item only when the item is `Any store` or its purchase rules include the selected store. With no store selected, every listed item SHALL be shown. An item with no explicit store restriction SHALL be `Any store`.

#### Scenario: Any store
- **WHEN** `Costco` is selected and `Milk` is `Any store`
- **THEN** `Milk` is shown

#### Scenario: Restricted here
- **WHEN** `Costco` is selected and `Paper towels` is restricted to `Costco`
- **THEN** `Paper towels` is shown

#### Scenario: Restricted elsewhere
- **WHEN** `Costco` is selected and `Fish` is restricted to `Whole Foods`
- **THEN** `Fish` is not shown

### Requirement: Filters only narrow
Search text, the category filter and the Urgent filter SHALL only remove items from the store-eligible set and SHALL NOT add any. Urgent SHALL NOT make an item appear at a store its rules exclude.

#### Scenario: Urgent elsewhere
- **WHEN** `Costco` is selected and `Fish` is Urgent and restricted to `Whole Foods`
- **THEN** `Fish` is not shown, with the Urgent filter on or off

#### Scenario: Category filter
- **WHEN** `Costco` is selected, the category filter is `Dairy`, and the eligible items are `Milk` (Dairy) and `Apples` (Produce)
- **THEN** only `Milk` is shown

### Requirement: Search
Search SHALL match an item's name as a substring, ignoring case, accents and repeated spaces. Empty search text SHALL match everything. Search SHALL NOT match notes.

#### Scenario: Accents ignored
- **WHEN** I search `jalapeno`
- **THEN** `Jalapeño peppers` matches

#### Scenario: Notes are not searched
- **WHEN** `Milk` has the note `whole` and I search `whole`
- **THEN** `Milk` does not match

### Requirement: Store summary
Every list, cart and catalog row SHALL end with a store summary: `Any store` for an item with no store restriction, otherwise the names of its stores. VoiceOver SHALL read the complete summary even when the visible text is shortened to fit.

#### Scenario: Unrestricted item
- **WHEN** `Milk` has no store restriction
- **THEN** its row ends with `Any store`

#### Scenario: Two stores
- **WHEN** `Coffee` is restricted to `Costco` and `Trader Joe's`
- **THEN** its row ends with both store names

### Requirement: Only buy here padlock
In a selected-store view, a row SHALL show a padlock before its store summary when the selected store is the only store the item may be bought at. Rows for items that may also be bought elsewhere SHALL show no padlock. With no store selected, no row SHALL show a padlock. VoiceOver SHALL convey the padlock's meaning.

#### Scenario: Only buy here
- **WHEN** `Costco` is selected and `Paper towels` is restricted to `Costco` alone
- **THEN** its row shows a padlock before `Costco`

#### Scenario: Can buy here
- **WHEN** `Costco` is selected and `Coffee` is restricted to `Costco` and `Trader Joe's`
- **THEN** its row shows no padlock

#### Scenario: Any store
- **WHEN** `Costco` is selected and `Milk` is `Any store`
- **THEN** its row shows no padlock

### Requirement: A missing store stays a restriction
When an item's rules name a store the app cannot find, the summary SHALL show `Unknown store` in its place and the item SHALL stay restricted. It SHALL NOT be treated as `Any store`.

#### Scenario: Only store is missing
- **WHEN** `Fish` is restricted to a store that cannot be found and `Costco` is selected
- **THEN** `Fish` is not shown at `Costco`, and with no store selected its row ends with `Unknown store`

### Requirement: Store selection is per device
The selected store SHALL be remembered on the device across launches and SHALL NOT change the store selected on any other device. One control SHALL clear the selection. When the selected store is deleted, the selection SHALL clear.

#### Scenario: Relaunch
- **WHEN** I select `Costco`, quit the app and open it again
- **THEN** `Costco` is still selected

#### Scenario: Cleared
- **WHEN** I clear the store selection
- **THEN** every listed item is shown and no row shows a padlock

#### Scenario: Selected store deleted
- **WHEN** `Aldi` is selected and I delete `Aldi` in Settings
- **THEN** no store is selected and every listed item is shown
