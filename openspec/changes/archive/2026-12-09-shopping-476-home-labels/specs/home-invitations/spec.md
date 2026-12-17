## MODIFIED Requirements

### Requirement: Command progress labels
While a command runs, a progress label SHALL show (identifier `shopping.home.progress` on Home details and `shopping.home.invitation.progress` on invitation pages and the name form): `Saving name…` (home rename), `Creating invitation…` (creating a link), `Checking invitation…` (`Check invitation`), `Preparing sharing…` (`Retry sharing preparation`), `Preparing invitation…` (`Share invitation`, `Share again`, `Share invitation again`), and the labels in the next requirement.

#### Scenario: Command progress labels
- **WHEN** the owner taps `Leave Home` and confirms
- **THEN** progress reads `Preparing to leave…` and then `Leaving home…`

### Requirement: More command progress labels
The other command progress labels SHALL be `Checking membership…` (preparing a removal), `Updating membership…` (removing), `Preparing to leave…`, `Leaving home…`, `Preparing to delete…`, `Deleting home…`, `Checking deletion…`, `Saving invitation…`, `Saving invitation name…`, `Preparing to cancel…` (preparing a cancellation) or `Removing draft…`.

#### Scenario: More command progress labels
- **WHEN** the owner confirms removing a member
- **THEN** progress reads `Checking membership…` and then `Updating membership…`
