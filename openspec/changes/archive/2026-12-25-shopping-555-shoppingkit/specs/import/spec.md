## ADDED Requirements

### Requirement: An export that does not hold together is refused
An export in which an item names a store, category or person the file does not contain, two catalog items share a name ignoring case, a name is blank, or a quantity is outside 1 to 99 SHALL be refused whole with a message saying what is wrong, and SHALL leave the Home exactly as it was.

#### Scenario: Missing store
- **WHEN** the file's `Fish` names the store `Harbor Market` and the file's stores do not include it
- **THEN** I am told `Fish` names a store that is not in the file, and my list and catalog are unchanged

### Requirement: A restriction with no store stays a restriction
An item the old app held as restricted with no store SHALL arrive restricted, with the store summary `Unknown store`. It SHALL NOT arrive as `Any store`.

#### Scenario: Restricted to nothing
- **WHEN** the old app had `Honey` restricted and with no store
- **THEN** after import `Honey` ends with `Unknown store` and is not shown when `Costco` is selected

### Requirement: One-time items in an import
A one-time item on the old app's list SHALL arrive as a one-time item on the list, outside the catalog. A one-time item that is not on the list SHALL NOT be imported.

#### Scenario: One-time item on the list
- **WHEN** the file holds the listed one-time item `Gift card`
- **THEN** after import `Gift card` is on the list and not in the catalog

### Requirement: An import clears undo
An import SHALL NOT be undoable, and changes made before it SHALL no longer be offered by Undo.

#### Scenario: Undo after import
- **WHEN** I remove `Milk` from the list and then import a file
- **THEN** Undo offers nothing
