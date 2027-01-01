# catalog Specification

## Purpose

Covers the catalog of reusable items and their purchase rules: what a catalog item remembers, how it is browsed and edited, and how it gets onto the list. How rules decide what a store view shows is in `store-views`. One-time items are in `one-time-items`.

## Requirements

### Requirement: What a catalog item remembers
A catalog item SHALL remember its name, category, purchase rules and an item note. It SHALL NOT remember quantity, the listing note or the assigned person from any listing.

#### Scenario: Reused details
- **WHEN** `Coffee` has category `Pantry`, stores `Costco` and the item note `whole bean`, is checked out and is added again
- **THEN** the new row is under `Pantry`, ends with `Costco` and shows `whole bean`

### Requirement: Purchase rules
A catalog item SHALL be either `Any store` or restricted to one or more named stores. A new item SHALL be `Any store`. Saving an item with no stores chosen SHALL make it `Any store`.

#### Scenario: Default
- **WHEN** I create `Milk` without choosing stores
- **THEN** `Milk` is `Any store` and appears in every store view when listed

#### Scenario: Restrict
- **WHEN** I restrict `Paper towels` to `Costco`
- **THEN** a listed `Paper towels` is shown when `Costco` is selected and not when `Whole Foods` is selected

### Requirement: Browse the catalog
The catalog SHALL list every catalog item grouped by category in Settings order. Each row SHALL show the item's name, its item note, a store summary as defined in `store-views` and whether the item is on the list. A catalog row SHALL NOT show a listing's quantity, note or person, or whose cart the item is in. The catalog SHALL support the same name search as the list. One-time items SHALL NOT appear.

#### Scenario: On-list marking
- **WHEN** `Milk` is on the list and `Bread` is not
- **THEN** the catalog marks `Milk` as on the list and does not mark `Bread`

#### Scenario: Listing details stay on the list
- **WHEN** `Milk` is listed with quantity 2 and the note `whole` and is in Alex's cart
- **THEN** its catalog row is marked as on the list and shows no quantity, no `whole` and no cart

### Requirement: Add to the list from the catalog
A catalog row SHALL offer adding its item to the list when it is not listed and removing it when it is. Adding SHALL NOT leave the catalog screen.

#### Scenario: Add
- **WHEN** I add `Bread` from its catalog row
- **THEN** `Bread` is on the list, the catalog is still showing, and the row is marked as on the list

### Requirement: Edit a catalog item
The shopper SHALL be able to change a catalog item's name, category, purchase rules and item note. A change SHALL show on the item's list and cart rows at once, on every member's devices once they sync.

#### Scenario: Rename while listed
- **WHEN** `Milk` is on the list and I rename it `Whole milk`
- **THEN** the list row reads `Whole milk` and there is still one row

### Requirement: Unique names
Two catalog items SHALL NOT have the same name, ignoring case and surrounding spaces. Renaming or creating an item to a name already in use SHALL be refused with a message naming the existing item.

#### Scenario: Duplicate name refused
- **WHEN** `Milk` exists and I rename `Oat drink` to `milk`
- **THEN** the rename is refused and both items keep their names

### Requirement: Delete asks first
Deleting a catalog item SHALL ask for confirmation, SHALL remove the item from the catalog, the list and every cart. Cancelling the confirmation SHALL change nothing.

#### Scenario: Delete
- **WHEN** I delete `Milk`, which is on the list, and confirm
- **THEN** `Milk` is gone from the catalog and from the list

#### Scenario: Cancel
- **WHEN** I start deleting `Milk` and cancel the confirmation
- **THEN** `Milk` is still in the catalog and on the list
