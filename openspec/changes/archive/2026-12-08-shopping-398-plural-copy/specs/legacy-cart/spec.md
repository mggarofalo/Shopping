## MODIFIED Requirements

### Requirement: Confirm Clear carted
Confirming SHALL clear each captured grocery that is still in the list, still carted and still at its captured revision, skipping the rest, without deleting catalog data. When at least one grocery was cleared, the result toast SHALL offer `Undo` (identifier `shopping.checkout.undo`).

#### Scenario: All cleared
- **WHEN** the user confirms a preview of three groceries that have not changed
- **THEN** all three leave In cart and the toast reads `Checked out 3 items`

#### Scenario: One item
- **WHEN** the user confirms a preview of one grocery that has not changed
- **THEN** the toast reads `Checked out 1 item`

#### Scenario: Change after preview
- **WHEN** one of three previewed groceries is edited on another device before confirm
- **THEN** two are cleared and the toast reads `Checked out 2; skipped 1 changed item` with `Undo`

#### Scenario: Confirm fails
- **WHEN** saving the clear fails
- **THEN** the sheet stays open with a `Couldn’t checkout` section showing the error and `Retry` (identifier `shopping.checkout.retry`)

#### Scenario: Nothing cleared
- **WHEN** every previewed grocery changed before confirm
- **THEN** the toast reads `Checked out 0; skipped 3 changed items` without `Undo`
