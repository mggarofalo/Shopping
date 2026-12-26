# household-settings Specification

## Purpose

Covers the Home's stores, categories and people, which every member shares and edits in Settings, and the diagnostics action. Members and invitations are in `home-sharing`. People here are names an item can be assigned to; they are not the same thing as members.

## Requirements

### Requirement: Stores
Any member SHALL be able to add, rename and reorder stores. Store names SHALL be unique ignoring case. A rename SHALL show in every store summary and store picker.

#### Scenario: Rename
- **WHEN** `Coffee` is restricted to `TJ` and I rename the store to `Trader Joe's`
- **THEN** the `Coffee` row ends with `Trader Joe's`

### Requirement: Categories
Any member SHALL be able to add, rename and reorder categories. The order set here SHALL be the order of sections on the list, in carts and in the catalog. `Uncategorized` SHALL always exist and SHALL NOT be deletable.

#### Scenario: Reorder
- **WHEN** I move `Dairy` above `Produce` in Settings
- **THEN** the list shows the `Dairy` section above the `Produce` section

### Requirement: A store or category in use cannot be deleted
Deleting a store that any item's purchase rules name, or a category that any item belongs to, SHALL be refused with a message saying how many items use it. Once no item uses it, deletion SHALL succeed. No item SHALL ever lose a store restriction or become `Any store` because a store was deleted.

#### Scenario: Store in use
- **WHEN** 4 items are restricted to `Costco` and I try to delete `Costco`
- **THEN** the deletion is refused and I am told 4 items use it

#### Scenario: Store no longer in use
- **WHEN** I move those 4 items to other stores and delete `Costco`
- **THEN** `Costco` is gone from the store picker

### Requirement: People
Any member SHALL be able to add, rename and delete people. A listed item SHALL be assignable to at most one person. Deleting a person SHALL clear that person from the items assigned to them and change nothing else about those items.

#### Scenario: Delete an assigned person
- **WHEN** `Milk` is assigned to `Sam` and I delete `Sam`
- **THEN** `Milk` is still listed, with no person

### Requirement: Send diagnostics
Settings SHALL offer `Send diagnostics`, which presents the system share sheet with the app's log for the current run. The log SHALL NOT be sent anywhere unless the shopper shares it.

#### Scenario: Share the log
- **WHEN** I tap `Send diagnostics`
- **THEN** the share sheet appears with a log file attached and nothing has been transmitted yet

### Requirement: Category and people names are unique
Category names SHALL be unique ignoring case and surrounding spaces, and so SHALL people's names. No category SHALL be named `Uncategorized`. Adding or renaming to a name already in use SHALL be refused with a message naming the existing one.

#### Scenario: Duplicate category
- **WHEN** `Dairy` exists and I add a category named `dairy`
- **THEN** the addition is refused and I am told `Dairy` already exists

#### Scenario: Reserved name
- **WHEN** I add a category named `uncategorized`
- **THEN** the addition is refused

### Requirement: Several entries in a row
The add field for stores, categories and people SHALL keep the keyboard up across Return, without dropping and raising it, and SHALL be empty after each add, so that several entries can be typed in a row. Return on an empty field SHALL put the keyboard away.

#### Scenario: Two stores in a row
- **WHEN** I tap the add field under Stores, type `Aldi`, press Return, type `Lidl` and press Return
- **THEN** `Aldi` and `Lidl` are stores and the keyboard rose once
