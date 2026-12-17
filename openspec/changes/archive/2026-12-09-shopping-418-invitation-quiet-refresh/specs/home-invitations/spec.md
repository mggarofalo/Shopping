## MODIFIED Requirements

### Requirement: Invitation status
An invitation's page SHALL show its name as the title and one status (`shopping.home.invitation.status.<id>`), chosen in this order: `Joined`, `Multiple links need review`, `Cancelling invitation…`, `Invitation cancelled`, `Invitation closed`, `Draft`, `Ready to share` (pending, never handed off), `Waiting to join` (pending, handed off) or `Check invitation`.

#### Scenario: Ready
- **WHEN** a link has been created and not yet shared
- **THEN** the status reads `Ready to share`

#### Scenario: Joined
- **WHEN** the invited person has accepted
- **THEN** the status reads `Joined` and the page shows `Joined as <member label>`

#### Scenario: Invitation gone
- **WHEN** the owner opens an invitation page whose record is gone, or whose members are hidden
- **THEN** the page says `This invitation is no longer available.`

#### Scenario: Members refreshing
- **WHEN** an invitation page is open while members are being read in the background
- **THEN** it shows no progress row; the page updates when the read finishes
