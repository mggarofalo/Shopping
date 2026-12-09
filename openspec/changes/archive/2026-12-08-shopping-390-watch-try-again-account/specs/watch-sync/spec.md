## MODIFIED Requirements

### Requirement: Account checks
The Watch SHALL ask iCloud for the account at launch, each time the app becomes active, when the shopper taps `Try again`, and when iCloud reports an account change. At launch it SHALL wait for that answer, or the failure to get one, before opening a store. It SHALL NOT poll. `Try again` SHALL ask once, then reread the store.

#### Scenario: Signed in after launch
- **WHEN** the Watch showed `Set up Shopping` while signed out, and the shopper signs in and returns to the app
- **THEN** the Watch checks the account and opens that account's store

#### Scenario: Try again after an account problem
- **WHEN** `Set up Shopping` shows `Your iCloud account is temporarily unavailable. Try again later.` and iCloud can now answer
- **THEN** tapping `Try again` checks the account and opens that account's store
