# new-app-export Specification

## Purpose

Covers `Export for the new app` in Settings: writing the active Home's stores, categories, people, catalog and outstanding list as one `shopping-export-1` file that the rewritten app's import accepts. The file format itself is owned by the rewritten app.

## Requirements

### Requirement: Export for the new app from Settings
Settings SHALL show a row `Export for the new app` (`shopping.settings.newAppExport`) in the active Home's section. Choosing it SHALL build one JSON file named `Shopping export.json` for the active Home without blocking the main actor and SHALL present the system share sheet with that file. The export SHALL NOT change any stored record. When the file cannot be built, the app SHALL show `Export failed` and present nothing to share.

#### Scenario: Share the file
- **WHEN** I choose `Export for the new app`
- **THEN** the share sheet offers `Shopping export.json` and my list, catalog and carts are unchanged

#### Scenario: Only the active Home
- **WHEN** I have two Homes and export while `Cabin` is active
- **THEN** the file holds only Cabin's stores, categories, people, catalog and list

### Requirement: The file holds the Home's current state
The file SHALL use the format `shopping-export-1` and SHALL hold the Home's stores and categories in Settings order, its people, every unarchived catalog item with its category, purchase rule and note, and every outstanding grocery (carted or not) as the grocery projection computes it, with its quantity, note, urgency and person.

#### Scenario: Catalog and list
- **WHEN** the catalog holds `Milk` in `Dairy` with the note `whole`, and `Milk` is on the list with quantity 2, Urgent, for `Sam`
- **THEN** the file's `Milk` has category `Dairy`, note `whole` and a listing with quantity 2, urgent and person `Sam`

#### Scenario: Grocery in a cart
- **WHEN** `Apples` is on the list and in a cart
- **THEN** the file's `Apples` has a listing and the file says nothing about the cart

#### Scenario: One-time grocery
- **WHEN** the one-time grocery `Gift card` is on the list
- **THEN** the file holds `Gift card` as a one-time item with a listing

### Requirement: The file leaves out the past and the archived
The file SHALL NOT hold purchase history, past checkouts, cart contents, recently cleared groceries or archived catalog items. Archived stores SHALL be written as ordinary stores. Archived categories and people SHALL be written only when an exported item names them.

#### Scenario: Purchased grocery
- **WHEN** `Bread` was checked out and is no longer outstanding
- **THEN** the file's `Bread` has no listing

#### Scenario: Archived category in use
- **WHEN** `Spices` is archived and `Salt` is still in it, and `Seasonal` is archived and unused
- **THEN** the file's categories include `Spices` and not `Seasonal`

### Requirement: Purchase rules keep their restriction
An item that is `Any store` in this app SHALL be written with no stores. An item with saved stores SHALL be written with those stores, archived ones included. An item that is restricted and has no store the file can name SHALL be written with `anyStore` false and SHALL NOT be written as `Any store`.

#### Scenario: Archived store in use
- **WHEN** `Fish` is restricted to the archived store `Harbor Market`
- **THEN** the file's stores include `Harbor Market` and `Fish` names it

#### Scenario: Restricted with no store
- **WHEN** a remembered grocery `Honey` has lost its catalog item
- **THEN** the file's `Honey` is a one-time item with `anyStore` false and no stores

### Requirement: The file is always importable
The export SHALL NOT write a file the new app's import refuses. Names SHALL be trimmed. Stores, categories, people and catalog items whose names repeat within their kind, ignoring case and surrounding spaces, SHALL keep the first name and number the rest as `Name (2)`, `Name (3)`. A record with a blank name SHALL be left out. An item SHALL name only stores, categories and people the file contains. A quantity above 99 SHALL be written as 99 and a quantity below 1 as no quantity.

#### Scenario: Two catalog items share a name
- **WHEN** the catalog holds `Milk` and `milk`
- **THEN** the file holds `Milk` and `milk (2)`

#### Scenario: Two stores share a name
- **WHEN** the Home has two stores named `Costco` and `Batteries` is restricted to the second
- **THEN** the file's stores are `Costco` and `Costco (2)` and `Batteries` names `Costco (2)`

#### Scenario: Large quantity
- **WHEN** `Water` is on the list with quantity 250
- **THEN** the file's `Water` listing has quantity 99
