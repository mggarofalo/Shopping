## MODIFIED Requirements

### Requirement: Clear operations and replays
A clear operation SHALL be recorded only when at least one grocery was cleared, and SHALL hold only the cleared groceries with their captured revisions. Confirming the same capture again SHALL clear nothing more and SHALL report the groceries the first confirmation cleared; a different capture reusing the same operation ID SHALL fail with the scope-changed error.

#### Scenario: Clear operations and replays
- **WHEN** every captured grocery changed before confirm
- **THEN** no operation is recorded and `Recently cleared` lists nothing new

#### Scenario: Partial clear
- **WHEN** a Clear carted captured 3 groceries and cleared 2
- **THEN** its operation holds only the 2 cleared groceries

#### Scenario: Retry after a saved clear
- **WHEN** a clear of 3 groceries saved but the sheet showed an error, and the user taps `Retry`
- **THEN** nothing more is cleared and the toast reads `Checked out 3 items` with `Undo`
