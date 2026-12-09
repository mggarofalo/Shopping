## MODIFIED Requirements

### Requirement: Editor errors keep the draft
A failed save, suggestion or removal SHALL keep the editor open with the draft and show a message for its cause. This is the complete list of the editor's messages; the rules that produce them are in grocery-needs.

#### Scenario: Quantity out of range
- **WHEN** a save is rejected for its quantity
- **THEN** the editor says `Enter a quantity from 1 to 99, or clear it.`

#### Scenario: Blank name
- **WHEN** a save is rejected for a blank name
- **THEN** the editor says `Enter an item name.`

#### Scenario: Store unavailable
- **WHEN** a remembered item's chosen store was deleted, or has conflicting records, at save time
- **THEN** the editor says `A selected store is unavailable. Choose an active store or Any store and try again.`

#### Scenario: One-time store unavailable
- **WHEN** a one-time grocery's chosen store was deleted, or the user changed its stores to only archived ones with `Any store` off, at save time
- **THEN** the editor says `A selected store is unavailable. Choose an active store or Any store and try again.`

#### Scenario: Category unavailable
- **WHEN** the chosen category is archived before the save commits
- **THEN** the editor says `This category is unavailable. Choose another category or Uncategorized.`

#### Scenario: Item archived
- **WHEN** the catalog item chosen under `Use existing` was archived before `Remember` commits
- **THEN** the editor says `This item is archived in Catalog. Restore it there before adding it again.`

#### Scenario: Saving a grocery whose item is archived
- **WHEN** the user edits and saves a remembered grocery whose catalog item was archived meanwhile
- **THEN** the save succeeds (grocery-needs)

#### Scenario: Conflicting records
- **WHEN** the item or grocery has duplicate or invalid saved records
- **THEN** the editor says `This item has conflicting saved records. Your draft has been kept and nothing was changed.`

#### Scenario: Scope changed
- **WHEN** the home, list, item or grocery changed during the write
- **THEN** the editor says `The item or household changed. Your draft has been kept; close it and reopen the current item.`

#### Scenario: Other command error
- **WHEN** any other grocery command error occurs
- **THEN** the editor says `The item could not be saved. Your draft has been kept; try again.`
