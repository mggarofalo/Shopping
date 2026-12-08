## MODIFIED Requirements

### Requirement: Invitation sheet problems
The sheet SHALL show a problem state with a way forward: `Couldn’t Join` with `Retry` (`shopping.invitation.retry`), and `Details` for an acceptance failure; `Sign In to iCloud`; `Couldn’t Load Home` with `Check Again` (`shopping.invitation.checkAgain`); `Couldn’t Open Home`; or `Invitation unavailable` when the entry is gone. Acceptance failures SHALL wait for an explicit `Retry`.

#### Scenario: Link no longer valid
- **WHEN** iCloud cannot find the invitation
- **THEN** the sheet shows `Couldn’t Join` and `Details` says `iCloud could not find this invitation. Ask the owner for a new link.`

#### Scenario: Offline
- **WHEN** acceptance fails because the network is unavailable
- **THEN** `Details` says `iCloud could not be reached. Check your connection and try again.`

#### Scenario: Signed out
- **WHEN** joining failed and no iCloud account is verified
- **THEN** the sheet shows `Sign In to iCloud` with `Sign in in iPhone Settings, then return here.` and `Retry`

#### Scenario: Import problem
- **WHEN** the home was accepted but its groceries could not be loaded because of an iCloud or unexplained failure
- **THEN** the sheet shows `Couldn’t Load Home` with `Check your connection and try again.` and `Check Again`

#### Scenario: Loading refused by the app
- **WHEN** loading stops because an earlier leave of the same home is unfinished
- **THEN** the sheet shows `Couldn’t Load Home` with `Finish leaving this home before joining it again. Your personal cart and history are retained.` and `Check Again`

#### Scenario: Retry fails
- **WHEN** `Retry` or `Check Again` throws
- **THEN** the sheet shows `Couldn’t Join` with `Try again.`

### Requirement: More acceptance failure texts
The remaining failure texts SHALL be `Joining was cancelled. You can try again.`; `iCloud did not allow this invitation. Ask the owner to check your access.` (permission); `The invitation could not be completed. Try again or ask the owner for a new link.` (other iCloud errors); the app's own message for an app error that has one, such as an unfinished leave of the same home; otherwise `The invitation could not be completed. Check your iCloud account and try again.` (errors from outside iCloud).

#### Scenario: More acceptance failure texts
- **WHEN** acceptance fails because iCloud refuses permission
- **THEN** the text is `iCloud did not allow this invitation. Ask the owner to check your access.`

#### Scenario: Rejoin before leaving finishes
- **WHEN** acceptance is refused because an earlier leave of the same home is unfinished
- **THEN** the text is `Finish leaving this home before joining it again. Your personal cart and history are retained.`
