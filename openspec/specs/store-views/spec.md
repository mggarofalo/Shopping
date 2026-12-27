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

### Requirement: Search
Search SHALL match an item's name as a substring, ignoring case, accents and repeated spaces. Empty search text SHALL match everything. Search SHALL NOT match notes.

#### Scenario: Accents ignored
- **WHEN** I search `jalapeno`
- **THEN** `Jalapeño peppers` matches

#### Scenario: Notes are not searched
- **WHEN** `Milk` has the note `whole` and I search `whole`
- **THEN** `Milk` does not match

### Requirement: Store summary
A list, cart or catalog row for an item restricted to stores SHALL end with a store summary: the names of its stores. A row for an item with no store restriction SHALL show no store summary. VoiceOver SHALL read `Any store` for an item with no store restriction, and SHALL read the complete summary even when the visible text is shortened to fit.

#### Scenario: Unrestricted item
- **WHEN** `Milk` has no store restriction
- **THEN** its row shows no store summary and VoiceOver reads `Any store`

#### Scenario: Two stores
- **WHEN** `Coffee` is restricted to `Costco` and `Trader Joe's`
- **THEN** its row ends with both store names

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
- **THEN** every listed item is shown

#### Scenario: Selected store deleted
- **WHEN** `Aldi` is selected and I delete `Aldi` in Settings
- **THEN** no store is selected and every listed item is shown

### Requirement: Search and the category filter only narrow
Search text and the category filter SHALL only remove items from the store-eligible set and SHALL NOT add any.

#### Scenario: Search elsewhere
- **WHEN** `Costco` is selected, `Fish` is restricted to `Whole Foods`, and I search for `Fish`
- **THEN** `Fish` is not shown

#### Scenario: Category filter
- **WHEN** `Costco` is selected, the category filter is `Dairy`, and the eligible items are `Milk` (Dairy) and `Apples` (Produce)
- **THEN** only `Milk` is shown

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

### Requirement: Store needs in words for VoiceOver
VoiceOver SHALL read a store's figures in words after its name: `<n> only here` and `<n> here or elsewhere`.

#### Scenario: VoiceOver
- **WHEN** `Costco` shows `● 1` and `○ 1` and VoiceOver reads its row
- **THEN** it reads `Costco, 1 only here, 1 here or elsewhere`
