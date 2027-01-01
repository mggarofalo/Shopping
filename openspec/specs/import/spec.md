# import Specification

## Purpose

Covers bringing the household's data from the old app into the new one. The old app exports one file; the new app's owner imports it. Until cutover the import can be repeated to refresh the new app from the old one, and the Import control is removed at cutover. The same file format supplies sample data for previews and tests.

## Requirements

### Requirement: Import from a file
The Home's owner SHALL be able to choose an export file from the old app through the system file picker in Settings. While the Home has no items, the empty grocery list SHALL offer the owner the same Import. Members who are not the owner SHALL NOT be offered Import.

#### Scenario: Owner imports
- **WHEN** I, the owner, choose the export file
- **THEN** the app asks me to confirm before changing anything

#### Scenario: Import from the empty list
- **WHEN** my Home has no items and I open the grocery list
- **THEN** the empty list offers Import, and after an import fills the list the offer is gone from it and remains in Settings

### Requirement: What is imported
An import SHALL bring in the old app's stores, categories with their order, people, catalog items with category, purchase rules and item note, and the current list with each listed item's quantity, listing note and person. A file that marks listed items Urgent SHALL still import, and the marking SHALL be left out.

#### Scenario: Catalog and list arrive
- **WHEN** the file holds 200 catalog items of which 12 are on the list
- **THEN** the catalog shows 200 items and the list shows those 12 with their quantities and notes

#### Scenario: Urgent in the file
- **WHEN** the file lists `Milk` with quantity 2 and marked Urgent
- **THEN** the import succeeds and `Milk` is on the list with quantity 2 and no Urgent marking

### Requirement: Restrictions stay restrictions
Every imported item SHALL keep its store restriction. A store the old app had archived SHALL arrive as an ordinary store, and no item SHALL become `Any store` unless it was `Any store` in the old app.

#### Scenario: Archived store
- **WHEN** the old app had `Fish` restricted to an archived store `Harbor Market`
- **THEN** after import `Harbor Market` is a store and `Fish` is restricted to it

### Requirement: Import replaces contents and keeps members
An import SHALL replace the Home's stores, categories, people, catalog and list with the file's, after a confirmation that says so. It SHALL keep the Home, its name and its members. Other members SHALL see the imported contents after sync.

#### Scenario: Refresh the trial
- **WHEN** I import, add `Test item` in the new app, and import a newer file from the old app
- **THEN** `Test item` is gone, the contents match the newer file, and Alex is still a member

### Requirement: Nothing past is imported
An import SHALL NOT bring in purchase history, past checkouts, cart contents or recently cleared items from the old app.

#### Scenario: Carts start empty
- **WHEN** the old app had 3 items in a cart at export
- **THEN** after import those 3 items are on the list and every cart is empty

### Requirement: A bad file changes nothing
When the chosen file is not a valid export, the app SHALL say so and SHALL leave the Home exactly as it was.

#### Scenario: Wrong file
- **WHEN** I choose a photo instead of an export file
- **THEN** I am told the file is not a Shopping export and my list and catalog are unchanged

### Requirement: An export that does not hold together is refused
An export in which an item names a store, category or person the file does not contain, two catalog items share a name ignoring case, a name is blank, or a quantity is outside 1 to 99 SHALL be refused whole with a message saying what is wrong, and SHALL leave the Home exactly as it was.

#### Scenario: Missing store
- **WHEN** the file's `Fish` names the store `Harbor Market` and the file's stores do not include it
- **THEN** I am told `Fish` names a store that is not in the file, and my list and catalog are unchanged

### Requirement: A restriction with no store stays a restriction
An item the old app held as restricted with no store SHALL arrive restricted, with the store summary `Unknown store`. It SHALL NOT arrive as `Any store`. No store's name SHALL make such an item buyable at that store.

#### Scenario: Restricted to nothing
- **WHEN** the old app had `Honey` restricted and with no store
- **THEN** after import `Honey` ends with `Unknown store` and is not shown when `Costco` is selected

#### Scenario: A store named Missing
- **WHEN** `Honey` arrived restricted to `Unknown store` and I add a store named `Missing`
- **THEN** `Honey` still ends with `Unknown store`, is not shown when `Missing` is selected, and `Missing` can be deleted

### Requirement: One-time items in an import
A one-time item on the old app's list SHALL arrive as a one-time item on the list, outside the catalog. A one-time item that is not on the list SHALL NOT be imported.

#### Scenario: One-time item on the list
- **WHEN** the file holds the listed one-time item `Gift card`
- **THEN** after import `Gift card` is on the list and not in the catalog
