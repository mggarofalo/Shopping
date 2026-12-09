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
- **WHEN** the join check before acceptance finds that saved membership information has not fully arrived
- **THEN** sync details say only `Saved membership information is still arriving. Check again before joining this home.`, with no prefix

#### Scenario: Outcome before the home arrives
- **WHEN** an invitation is accepted or refused while the Watch shows `Set up Shopping`
- **THEN** `Set up Shopping` shows the same message

#### Scenario: Check fails after acceptance
- **WHEN** CloudKit accepted the share and the join check or account check that follows fails
- **THEN** sync details say `Invitation accepted.` followed by the reason, the button reads `Sync needs attention`, and nothing says the invitation could not be accepted

### Requirement: Passing sync messages clear
A history-refresh failure SHALL clear at the next successful history import. `Invitation accepted. Waiting for your household to arrive.` SHALL be information, not attention, and SHALL clear once an import brings changes. An acceptance reported with a warning SHALL need attention and clear the same way.

#### Scenario: History failure passes
- **WHEN** a history refresh failed and a later history import succeeds
- **THEN** its message clears, and the button no longer reads `Sync needs attention` for it

#### Scenario: Invitation accepted
- **WHEN** an invitation was accepted and nothing else needs attention
- **THEN** sync details include `Invitation accepted. Waiting for your household to arrive.` and the title is not `Sync needs attention`

#### Scenario: Household arrives after acceptance
- **WHEN** an invitation was accepted and an import then brings changes
- **THEN** the acceptance message clears
