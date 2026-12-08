## MODIFIED Requirements

### Requirement: Unfinished local deletion
A confirmed local deletion that has not completed SHALL be shown in `Home Settings`, including after leaving and returning to the screen, with a check instead of another deletion.

#### Scenario: Uncertain confirmation
- **WHEN** confirming a local deletion throws
- **THEN** the screen shows `Couldn’t confirm deletion. Check status.` (identifier `shopping.home.deletionError`) together with the stage text, `Deletion needs attention.` or `Deleting home…` (identifier `shopping.home.deletionStatus`), and `Check Deletion` (identifier `shopping.home.checkDeletion`); if the check finds the deletion completed, only the error shows

#### Scenario: Other errors
- **WHEN** preparing or checking a local deletion fails
- **THEN** the screen shows `Couldn’t prepare deletion. Try again.` or `Couldn’t check deletion. Try again.` (identifier `shopping.home.deletionError`)

#### Scenario: Refused before anything was recorded
- **WHEN** confirming a local deletion is refused before the deletion is recorded, for example because the home changed
- **THEN** the screen shows the reason, such as `This home changed. Reopen Home Settings.` (identifier `shopping.home.deletionError`), without a deletion status or `Check Deletion`, and `Delete Home` stays enabled
