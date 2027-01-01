## MODIFIED Requirements

### Requirement: Import from a file
The Home's owner SHALL be able to choose an export file from the old app through the system file picker in Settings. While the Home has no items, the empty grocery list SHALL offer the owner the same Import. Members who are not the owner SHALL NOT be offered Import.

#### Scenario: Owner imports
- **WHEN** I, the owner, choose the export file
- **THEN** the app asks me to confirm before changing anything

#### Scenario: Import from the empty list
- **WHEN** my Home has no items and I open the grocery list
- **THEN** the empty list offers Import, and after an import fills the list the offer is gone from it and remains in Settings
