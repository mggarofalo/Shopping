## MODIFIED Requirements

### Requirement: Undo failure keeps the toast
Undo SHALL restore off the main actor, ignore further taps on the same `Undo` while it runs, and close the toast only after the restore returns. If it throws, an alert titled `Couldn’t undo remove` SHALL show the error's description and the `Item removed` toast SHALL stay. A refused or failed `Undo` SHALL play no haptic.

#### Scenario: Undo failure keeps the toast
- **WHEN** the user taps `Undo` and the restore throws
- **THEN** the alert `Couldn’t undo remove` appears and the toast stays

#### Scenario: Undo while the writer is busy
- **WHEN** the user taps `Undo` while sync holds the persistence writer
- **THEN** the screen stays responsive and the toast closes once the restore finishes
