## MODIFIED Requirements

### Requirement: Filters persist per home
The selected store, include and exclude stores, `Urgent only` and category SHALL be saved on the device per home and restored when that home is selected again, including after relaunch. An iCloud home's saved view SHALL be keyed to the account and home, and the device-local home's to its household ID. Once the home's list is resolved, stores and categories that are no longer active SHALL be dropped from the saved view; while it is unresolved the saved view SHALL be kept unchanged.

#### Scenario: Switching homes
- **WHEN** the user selects Costco in Home A, switches to Home B and back to Home A
- **THEN** Costco is selected again in Home A and Home B keeps its own view

#### Scenario: Archived store dropped
- **WHEN** the saved view selects Costco and Costco is archived
- **THEN** no store is selected

#### Scenario: List briefly unresolved
- **WHEN** the saved view selects Costco and the home's list is briefly unresolved, then resolves with Costco still active
- **THEN** Costco is still selected, including after relaunch
