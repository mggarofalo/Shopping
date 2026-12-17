## MODIFIED Requirements

### Requirement: Catalog Undo waits for the restore
`Undo` on the `Removed from grocery list` toast SHALL restore off the main actor and keep the toast, ignoring further taps on it, until the restore returns. The toast SHALL close once the restore returns, including when nothing could be restored. If the restore throws, the toast SHALL stay so `Undo` can be tried again, and while Catalog is open the alert `Couldn’t update Catalog` SHALL show the error.

#### Scenario: Undo failure keeps the toast
- **WHEN** the user taps `Undo` while Catalog is open and the restore throws
- **THEN** the alert `Couldn’t update Catalog` appears and the `Removed from grocery list` toast with `Undo` stays

#### Scenario: Undo closes the toast after the restore
- **WHEN** the user taps `Undo` and the grocery is restored
- **THEN** the toast closes only after the grocery has returned to the list

#### Scenario: Undo from a replaced screen
- **WHEN** the user taps `Undo` after the Catalog screen that removed the grocery was replaced
- **THEN** nothing is restored and the toast stays
