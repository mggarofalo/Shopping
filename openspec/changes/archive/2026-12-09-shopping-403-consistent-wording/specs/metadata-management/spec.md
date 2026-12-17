## MODIFIED Requirements

### Requirement: Batch delete review
Batch Delete of stores or people SHALL first show a dialog titled `Delete selected stores?` or `Delete selected people?` that counts what will happen and ends `Changes made after this review will be skipped.` Retained records SHALL read `1 will be retained because it is` or `<n> will be retained because they are`. The confirm button SHALL read `Delete`. Categories SHALL have no multi-record delete.

#### Scenario: Delete summary
- **WHEN** the user selects three stores, two unused and one active store in use, and taps Delete
- **THEN** the dialog says `2 will be permanently deleted. 1 will be archived. Changes made after this review will be skipped.`

#### Scenario: Already archived record in a delete
- **WHEN** the selection includes an archived store that is still in use
- **THEN** the dialog counts it as `1 will be retained because it is already in that state or must remain recoverable`

#### Scenario: Two retained records
- **WHEN** the selection includes two archived stores that are still in use
- **THEN** the dialog counts them as `2 will be retained because they are already in that state or must remain recoverable`

#### Scenario: Nothing still available
- **WHEN** no selected record is still available at review
- **THEN** the dialog reads `No selected records are still available. Changes made after this review will be skipped.`

#### Scenario: Mixed batch delete
- **WHEN** the user selects an unused store and a store in use, taps Delete and confirms
- **THEN** the unused store is deleted, the used store is archived, and the result reads `Deleted 1. Archived 1 still in use instead of deleting.`

#### Scenario: Confirm a people delete
- **WHEN** the user selects people and taps Delete
- **THEN** the dialog's confirm button reads `Delete`, as it does for stores
