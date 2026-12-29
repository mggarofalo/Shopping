## MODIFIED Requirements

### Requirement: Cancel an invitation
The owner SHALL be able to cancel a pending invitation from the member list with one action, without confirming. A cancelled invitation's link SHALL NOT admit anyone.

#### Scenario: Cancelled link
- **WHEN** I cancel the invitation for `Alex` and Alex then opens the link
- **THEN** Alex is not brought into the Home and is told the invitation is no longer valid

#### Scenario: No confirmation
- **WHEN** I cancel the invitation for `Alex`
- **THEN** `Alex` leaves the member list and nothing is presented
