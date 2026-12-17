## ADDED Requirements

### Requirement: Clear carted Undo waits for the restore
The checkout toast SHALL stay, ignoring further taps on `Undo`, until the restore returns, and close once it returns. If the restore throws, the alert `Couldn’t update groceries in cart` SHALL show the error and the checkout toast SHALL stay so `Undo` can be tried again.

#### Scenario: Undo failure keeps the toast
- **WHEN** the user taps `Undo` and the restore throws
- **THEN** the alert `Couldn’t update groceries in cart` appears and the checkout toast with `Undo` stays
