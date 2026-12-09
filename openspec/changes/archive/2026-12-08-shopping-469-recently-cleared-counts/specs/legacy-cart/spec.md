## MODIFIED Requirements

### Requirement: Confirm Clear carted
Confirming SHALL clear each captured grocery that is still in the list, still carted and still at its captured revision, skipping the rest, without deleting catalog data. When at least one grocery was cleared, the result toast SHALL offer `Undo` (identifier `shopping.checkout.undo`).

#### Scenario: All cleared
- **WHEN** the user confirms a preview of three groceries that have not changed
- **THEN** all three leave In cart and the toast reads `Checked out 3 items`

#### Scenario: One item
- **WHEN** the user confirms a preview of one grocery that has not changed
- **THEN** the toast reads `Checked out 1 items` (the toast has no singular form)

#### Scenario: Change after preview
- **WHEN** one of three previewed groceries is edited on another device before confirm
- **THEN** two are cleared and the toast reads `Checked out 2; skipped 1 changed items` with `Undo`

#### Scenario: Confirm fails
- **WHEN** saving the clear fails
- **THEN** the sheet stays open with a `Couldn’t checkout` section showing the error and `Retry` (identifier `shopping.checkout.retry`)

#### Scenario: Nothing cleared
- **WHEN** every previewed grocery changed before confirm
- **THEN** the toast reads `Checked out 0; skipped 3 changed items` without `Undo`

### Requirement: Clear operations and replays
A clear operation SHALL be recorded only when at least one grocery was cleared, and SHALL hold only the cleared groceries with their captured revisions. Confirming the same capture again SHALL clear nothing more; a different capture reusing the same operation ID SHALL fail with the scope-changed error.

#### Scenario: Clear operations and replays
- **WHEN** every captured grocery changed before confirm
- **THEN** no operation is recorded and `Recently cleared` lists nothing new

#### Scenario: Partial clear
- **WHEN** a Clear carted captured 3 groceries and cleared 2
- **THEN** its operation holds only the 2 cleared groceries
