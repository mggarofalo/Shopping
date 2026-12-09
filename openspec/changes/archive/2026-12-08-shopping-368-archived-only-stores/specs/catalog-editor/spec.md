## MODIFIED Requirements

### Requirement: Catalog editor errors
A failed save SHALL keep the form and show the reason in it.

#### Scenario: Only archived stores
- **WHEN** the user changes the stores to only archived ones with `Any store` off and saves
- **THEN** the editor says `Choose an active store or turn on Any store. Check for unavailable stores.`

#### Scenario: Unchanged archived-only stores
- **WHEN** the item may only be bought at the archived Costco and the user renames it without changing its stores
- **THEN** the save succeeds

#### Scenario: Store removed
- **WHEN** a selected store was deleted before the save
- **THEN** the editor says `Choose an active store or turn on Any store. Check for unavailable stores.`

#### Scenario: Category unavailable
- **WHEN** a newly chosen category was archived before the save
- **THEN** the editor says `Choose an available category or Uncategorized.`

#### Scenario: Name taken meanwhile
- **WHEN** another item took the same name before the save and the toggle is off
- **THEN** the editor says `An item with this name already exists. Choose it or confirm a distinct item.`

#### Scenario: Item gone during the save
- **WHEN** the item disappears while the save runs
- **THEN** the editor says `This catalog item is no longer available. Your draft has been kept.`

#### Scenario: Home unavailable
- **WHEN** the editor's home is no longer the open, writable home
- **THEN** the editor says `This household is unavailable. Your draft is still here.` and Save is disabled
