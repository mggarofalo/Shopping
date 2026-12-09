## MODIFIED Requirements

### Requirement: Undo failure keeps the toast
If Undo throws, an alert titled `Couldn’t undo remove` SHALL show the error's description and the `Item removed` toast SHALL stay. A refused or failed `Undo` SHALL play no haptic.

#### Scenario: Undo failure keeps the toast
- **WHEN** the user taps `Undo` and the restore throws
- **THEN** the alert `Couldn’t undo remove` appears and the toast stays
