## MODIFIED Requirements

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
- **THEN** the leave fails with `Finish leaving this home before joining it again. Your personal cart and history are retained.`
