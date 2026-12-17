## MODIFIED Requirements

### Requirement: Clear carted Undo waits for the restore
The checkout toast SHALL stay, ignoring further taps on `Undo`, until the restore returns, and close once it returns. If the restore throws, the checkout toast SHALL stay so `Undo` can be tried again, and while In cart is open the alert `Couldn’t update groceries in cart` SHALL show the error.

#### Scenario: Undo failure keeps the toast
- **WHEN** the user taps `Undo` while In cart is open and the restore throws
- **THEN** the alert `Couldn’t update groceries in cart` appears and the checkout toast with `Undo` stays
