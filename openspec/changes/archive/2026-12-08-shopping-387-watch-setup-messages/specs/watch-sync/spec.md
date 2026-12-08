## MODIFIED Requirements

### Requirement: Invitation acceptance
When watchOS hands the app a household invitation, the Watch SHALL accept it only with a freshly confirmed account, a matching container, no public permission, a private-user role with read-write or read-only permission, a pending or accepted status, and the account's shared store. The outcome SHALL be reported in sync details and, while no home is shown, on `Set up Shopping`.

#### Scenario: Accepted
- **WHEN** a valid invitation is accepted
- **THEN** sync details say `Invitation accepted. Waiting for your household to arrive.`

#### Scenario: Still leaving the home
- **WHEN** the shopper has not finished leaving the invited home
- **THEN** it is not accepted and sync details say `Finish leaving this home before joining it again. Your personal cart and history are retained.`

#### Scenario: Rejected invitation
- **WHEN** the invitation fails any check other than the membership checks in the next scenario and `Still leaving the home`
- **THEN** it is not accepted and sync details begin `The household invitation could not be accepted.`

#### Scenario: Membership information still arriving
- **WHEN** the join check, before or after acceptance, finds that saved membership information has not fully arrived
- **THEN** sync details say only `Saved membership information is still arriving. Check again before joining this home.`, with no prefix

#### Scenario: Outcome before the home arrives
- **WHEN** an invitation is accepted or refused while the Watch shows `Set up Shopping`
- **THEN** `Set up Shopping` shows the same message
