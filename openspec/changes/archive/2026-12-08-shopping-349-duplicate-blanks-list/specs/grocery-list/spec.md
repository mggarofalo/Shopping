## MODIFIED Requirements

### Requirement: Failed list read
When a read of the list fails before any rows were shown for the current list, Groceries SHALL show the failed state and raise an alert titled `Couldn’t load groceries` with the error's description. When rows were shown, Groceries SHALL keep them and show `Showing the last list that loaded` (`shopping.groceries.staleNotice`) with the error's description and `Try Again`.

#### Scenario: First read fails
- **WHEN** the first read of the list fails
- **THEN** the screen shows `Couldn’t load groceries` and an alert appears

#### Scenario: Duplicate record arrives
- **WHEN** an import leaves two groceries with the same ID while the list is on screen
- **THEN** the other groceries stay listed and no alert appears

#### Scenario: Later read fails
- **WHEN** the list loaded and a later read of it fails
- **THEN** the earlier rows stay and the stale notice shows the error with `Try Again`
