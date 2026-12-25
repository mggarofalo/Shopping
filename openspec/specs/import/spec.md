# import Specification

## Purpose

Covers bringing the household's data from the old app into the new one. The old app exports one file; the new app's owner imports it. Until cutover the import can be repeated to refresh the new app from the old one, and the Import control is removed at cutover. The same file format supplies sample data for previews and tests.

## Requirements

### Requirement: Import from a file
The Home's owner SHALL be able to choose an export file from the old app through the system file picker in Settings. Members who are not the owner SHALL NOT be offered Import.

#### Scenario: Owner imports
- **WHEN** I, the owner, choose the export file
- **THEN** the app asks me to confirm before changing anything

### Requirement: What is imported
An import SHALL bring in the old app's stores, categories with their order, people, catalog items with category, purchase rules and item note, and the current list with each listed item's quantity, listing note, urgency and person.

#### Scenario: Catalog and list arrive
- **WHEN** the file holds 200 catalog items of which 12 are on the list
- **THEN** the catalog shows 200 items and the list shows those 12 with their quantities and notes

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
