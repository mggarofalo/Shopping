## MODIFIED Requirements

### Requirement: Restore from Recently cleared
Tapping an operation SHALL restore its groceries that were not changed or replaced since, and report the result. The skipped count SHALL be the number of groceries the operation cleared minus the number restored. The row SHALL be disabled while its restore runs.

#### Scenario: Full restore
- **WHEN** the user restores an operation that cleared 3 unchanged groceries
- **THEN** the toast reads `Restored 3 items`, or `Restored 1 item` for one

#### Scenario: Partial restore
- **WHEN** one of 3 cleared groceries was re-added since
- **THEN** the toast reads `Restored 2; skipped 1 with newer changes.`

#### Scenario: Checkout that skipped some at confirm
- **WHEN** a Clear carted captured 3 groceries, cleared 2, and the user restores it with nothing changed
- **THEN** the toast reads `Restored 2 items`

#### Scenario: Nothing to restore
- **WHEN** the user restores an operation a second time
- **THEN** a notice reads `Nothing restored. These groceries were already restored or have newer changes.`
