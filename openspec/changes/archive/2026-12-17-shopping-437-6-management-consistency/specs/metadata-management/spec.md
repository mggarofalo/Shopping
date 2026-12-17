## MODIFIED Requirements

### Requirement: Selection bar
A bottom bar SHALL offer Delete (enabled with a selection), Archive (enabled when a selected record is active), Restore (enabled when one is archived) and Edit (enabled when exactly one is selected, opening its rename sheet). On every screen the whole bar SHALL be disabled while a batch is pending or the home is unreadable. Identifiers SHALL be `shopping.<stores|categories|people>.select`, `.add`, `.done`, `.selectAll`, `.batchDelete`, `.batchArchive`, `.batchRestore` and `.batchEdit`.

#### Scenario: Categories delete one at a time
- **WHEN** two categories are selected
- **THEN** Delete, Edit and `Merge Into` are disabled

#### Scenario: One category selected
- **WHEN** exactly one category is selected in a home with two or more categories
- **THEN** Delete behaves as the row's Delete, and `Merge Into` (identifier `shopping.categories.merge`) is enabled

#### Scenario: Double tap on Archive
- **WHEN** the user selects a store and taps Archive twice quickly
- **THEN** one batch runs, and the bar stays disabled until it finishes

### Requirement: Batch actions
A batch SHALL capture each selected record's revision, then apply only to records unchanged since, counting records that changed or disappeared after the capture as skipped. A selected record already missing or in another home at capture SHALL be left out silently, in no count. Batch Archive and Restore SHALL apply at once. After a batch the app SHALL leave selection mode and show an alert titled `Batch update complete`.

#### Scenario: Record changed after review
- **WHEN** one of two selected people is renamed on another device after the delete dialog appeared, and the user confirms
- **THEN** the unchanged person is processed and the result includes `Skipped 1 changed`

#### Scenario: People batch result
- **WHEN** the user archives two selected people
- **THEN** selection mode ends and an alert titled `Batch update complete` reports the result

## ADDED Requirements

### Requirement: Batch dropped when the selection changes
On every screen, a batch whose selection changed while its records were being read SHALL be dropped without a change and without a result alert.

#### Scenario: Selection changed during a batch
- **WHEN** the user taps Archive with one store selected and selects another store before the batch applies
- **THEN** neither store is archived and no result alert appears
