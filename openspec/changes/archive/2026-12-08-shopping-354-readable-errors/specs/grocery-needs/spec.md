## ADDED Requirements

### Requirement: Command errors read as plain language
Every `NeedServiceError` and `PersistencePermissionError` SHALL describe itself in a plain sentence, so an alert that shows an error's description never shows a type name or error number. A refused insert, update or delete SHALL read `You can’t change this home. Ask the owner for editing access.`

#### Scenario: Duplicate record in an alert
- **WHEN** a Groceries command fails with `invalidOccurrenceIdentity`
- **THEN** the alert reads `This grocery has conflicting saved copies. Nothing was changed.`

#### Scenario: Read-only home
- **WHEN** a write is refused by the home's permissions
- **THEN** the alert reads `You can’t change this home. Ask the owner for editing access.`
