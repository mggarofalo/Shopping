## MODIFIED Requirements

### Requirement: Category Undo waits for the restore
The delete or merge toast SHALL stay, ignoring further taps on `Undo`, until the restore returns. It SHALL close once the restore returns, including when the undo is refused because a newer change was kept. If the restore throws, the toast SHALL stay so `Undo` can be tried again, and while Categories is open the error SHALL show.

#### Scenario: Undo failure keeps the toast
- **WHEN** the user taps `Undo` while Categories is open and the restore throws
- **THEN** the error shows and the delete or merge toast with `Undo` stays

#### Scenario: Refused undo closes the toast
- **WHEN** a category with the same UUID already exists and the user taps `Undo`
- **THEN** the `Undo` toast closes and a failure toast reads `Couldn’t undo. A newer category change was kept.`
