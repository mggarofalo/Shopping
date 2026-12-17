## ADDED Requirements

### Requirement: Catalog Undo waits for the restore
`Undo` on the `Removed from grocery list` toast SHALL restore off the main actor and keep the toast, ignoring further taps on it, until the restore returns. The toast SHALL close once the restore returns, including when nothing could be restored. If the restore throws, the alert `Couldn’t update Catalog` SHALL show the error and the toast SHALL stay so `Undo` can be tried again.

#### Scenario: Undo failure keeps the toast
- **WHEN** the user taps `Undo` and the restore throws
- **THEN** the alert `Couldn’t update Catalog` appears and the `Removed from grocery list` toast with `Undo` stays

#### Scenario: Undo closes the toast after the restore
- **WHEN** the user taps `Undo` and the grocery is restored
- **THEN** the toast closes only after the grocery has returned to the list
