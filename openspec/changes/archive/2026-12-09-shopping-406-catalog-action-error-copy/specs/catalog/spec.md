## MODIFIED Requirements

### Requirement: Catalog load states
While the first read runs, Catalog SHALL show `Loading catalog…` (`shopping.catalog.loading`). A failed read SHALL show `Couldn’t load catalog` with `Try Again` (`shopping.catalog.loadFailed`) and an alert titled `Couldn’t update Catalog`. Two stored items sharing one UUID SHALL fail the whole read, with the alert text `Some shared items have conflicting identities.`

#### Scenario: Empty catalog
- **WHEN** a home has no active catalog items and nothing narrows the list
- **THEN** Catalog shows `No remembered items` with `Save items here to reuse their purchase rules.` and a `New catalog item` button

#### Scenario: Everything filtered out
- **WHEN** search text, the selected store or filters hide every item
- **THEN** Catalog shows `No matching items` with `Your filters may hide saved items.` and `Reset filters`, which clears the search text, store and filters

#### Scenario: Load failure
- **WHEN** Catalog cannot be read
- **THEN** it shows `Couldn’t load catalog` with `Try Again`

### Requirement: Remove from list in Catalog
An item with one active grocery SHALL offer `Remove from list`. It SHALL clear the grocery the row captured, keep the catalog item, stay in Catalog and show `Removed from grocery list` with `Undo` (`shopping.catalog.undoRemove`) for 10 seconds. A grocery that changed since the row was read SHALL NOT be removed.

#### Scenario: Remove and undo
- **WHEN** the user removes `Eggs` from the list in Catalog and taps `Undo`
- **THEN** the same `Eggs` grocery returns and the user is still in Catalog

#### Scenario: Undo blocked
- **WHEN** the grocery changed after removal and the user taps `Undo`
- **THEN** an alert says `The grocery changed after removal and could not be restored. Review the current list.`

#### Scenario: Stale removal
- **WHEN** the grocery was edited after Catalog read it and the user taps `Remove from list`
- **THEN** an alert says `The household or selected details changed. Try again.` and the grocery stays

### Requirement: Stale delete is refused
The command SHALL change nothing if the item was edited, archived or restored since that preview, raising `Couldn’t update Catalog` with `The household or selected details changed. Try again.`, or `This catalog item is no longer available.` when the item is gone.

#### Scenario: Stale delete is refused
- **WHEN** the user previews deleting `Milk` and another device renames it before the user confirms
- **THEN** nothing changes and `Couldn’t update Catalog` says `The household or selected details changed. Try again.`
