## MODIFIED Requirements

### Requirement: Members come from a fresh read of the share
Home details SHALL list members under `Members` (`shopping.home.membersHeading`) from a fresh server read of the home's share. A listed participant's role SHALL be `Contributor` when its share permission is read-write and read-only otherwise; the viewer's own row SHALL take its role from the viewer's access, which also requires the home to be editable.

#### Scenario: Unshared home
- **WHEN** an owner opens details of a home that has never been shared
- **THEN** Members shows one row, `You`, with the detail `Owner`

#### Scenario: Pending participant
- **WHEN** a share has one accepted contributor and one pending participant
- **THEN** Members lists the owner and the contributor, and the pending participant appears only under Invitations

#### Scenario: Own row follows access
- **WHEN** the viewer's share permission is read-write but the home cannot be edited
- **THEN** the viewer's own row shows `Read-only access`, not `Contributor`

### Requirement: Member actions menu
A member row SHALL have an actions menu (`shopping.home.memberActions.<participantID>`, labelled `Actions for <title>`) only for an owner viewing another, non-owner member. Because pending participants are listed under Invitations, the menu SHALL offer `Remove member` (`shopping.home.remove.<participantID>`), whatever the member's role.

#### Scenario: Owner's own row
- **WHEN** the owner views Members
- **THEN** their own row has no actions menu

### Requirement: Remove a member or cancel an invitation
Removing or cancelling SHALL need confirmation, and the owner and current user SHALL never be targets. On confirm (`shopping.home.confirmRemoval`) the removal SHALL be recorded privately first, then applied to the share only if its members and change tag still match. A participant with a recorded removal SHALL never be shared again.

#### Scenario: Cancel confirmation
- **WHEN** the owner taps `Cancel invitation` for the named invitation `Ana Lee`
- **THEN** the alert reads `Cancel invitation to “Ana Lee”?` with `This link will no longer let someone join.`, `Cancel Invitation` and `Keep Invitation`

#### Scenario: Cancel an unnamed invitation
- **WHEN** the owner cancels a pending participant with no name or email
- **THEN** the alert title reads `Cancel invitation?`

#### Scenario: Remove confirmation
- **WHEN** the owner taps `Remove member` for `Sam` in `Garofalo Home`
- **THEN** the alert reads `Remove “Sam”?` with `They’ll lose access to “Garofalo Home”.`, `Remove Member` and `Cancel`

#### Scenario: Keep the invitation
- **WHEN** the owner taps `Keep Invitation`
- **THEN** nothing is recorded and the invitation remains

### Requirement: Leave a home
An accepted, non-owner member SHALL be able to leave with `Leave Home` (`shopping.home.leave`) after confirming. Leaving SHALL record the leave and block the home's effects in one private save, then purge that exact shared zone at most once. The personal cart and history SHALL be kept, no other home SHALL be selected automatically, and Home details SHALL then show the leave's stage (`shopping.home.leaveStatus`).

#### Scenario: Confirmation
- **WHEN** a contributor taps `Leave Home` in `Garofalo Home`
- **THEN** the alert reads `Leave “Garofalo Home”?` with `You’ll need another invite to rejoin.`, `Leave Home` (`shopping.home.confirmLeave`) and `Cancel` (`shopping.home.cancelLeave`)

#### Scenario: Unsent checkouts and undos
- **WHEN** the member confirms leaving while a checkout or undo for this home has not been published
- **THEN** the alert also reads `Unsent checkouts and undos won’t reach this home.`

#### Scenario: Not an accepted member
- **WHEN** a participant who has not accepted opens Home details
- **THEN** `Leave Home` is disabled, and a leave attempted anyway fails with `Only an accepted member can leave this home.`

#### Scenario: Shared zone holds another home
- **WHEN** the shared zone contains another home
- **THEN** the leave fails with `This shared zone contains another home. Leaving it is unavailable.`

#### Scenario: Uncertain outcome
- **WHEN** the leave cannot be shown complete after submission: the recording save returns no confirmation, the purge returns no zone or a different zone, or home data is still present after the purge
- **THEN** the error reads `Leaving this home is still being verified. Your cart and history are retained.`

#### Scenario: iCloud error during the leave
- **WHEN** the purge or membership call fails with a CloudKit error
- **THEN** the error uses the CloudKit error messages above, such as `iCloud is busy. Try again in a moment.`

#### Scenario: Another leave of the same zone unfinished
- **WHEN** the member tries to leave while an earlier leave of the same shared zone is unresolved
- **THEN** the leave fails with `An earlier leave of this home is unfinished. Finish it from Homes first.`
