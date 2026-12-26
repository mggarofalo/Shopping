## MODIFIED Requirements

### Requirement: What is imported
An import SHALL bring in the old app's stores, categories with their order, people, catalog items with category, purchase rules and item note, and the current list with each listed item's quantity, listing note and person. A file that marks listed items Urgent SHALL still import, and the marking SHALL be left out.

#### Scenario: Catalog and list arrive
- **WHEN** the file holds 200 catalog items of which 12 are on the list
- **THEN** the catalog shows 200 items and the list shows those 12 with their quantities and notes

#### Scenario: Urgent in the file
- **WHEN** the file lists `Milk` with quantity 2 and marked Urgent
- **THEN** the import succeeds and `Milk` is on the list with quantity 2 and no Urgent marking

## REMOVED Requirements

### Requirement: An import clears undo
**Reason**: Undo is no longer offered outside In my cart, and only right after a checkout, so there is nothing for a person to observe after an import.
**Migration**: None. An import still leaves nothing to undo.
