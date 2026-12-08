## MODIFIED Requirements

### Requirement: Loading and setup screens
The Watch SHALL show `Loading groceries` until its first read finishes. If that read fails, it SHALL show `Groceries unavailable`, the error and `Try again`. When it has no usable account store or no home to show, it SHALL show `Set up Shopping`, a message and `Try again`.

#### Scenario: Household not synced yet
- **WHEN** the account store opens and holds no home and no saved cart
- **THEN** the screen shows `Set up Shopping` with `Waiting for your household to sync from iCloud. Accept a household invitation or finish setup on your iPhone.` and `Try again`

#### Scenario: iCloud download failing before any home arrives
- **WHEN** no home has arrived and iCloud reports a failed operation
- **THEN** the message is the iCloud failure sentence, for example `iCloud download failed. iCloud storage is full. Free some iCloud space to resume syncing.`

#### Scenario: Signed out
- **WHEN** the Watch has no iCloud account
- **THEN** the message is `Sign in to iCloud to set up your personal cart.`

#### Scenario: Account temporarily unavailable with nothing saved
- **WHEN** iCloud cannot say which account is signed in and the Watch has no saved account
- **THEN** the message is `Your iCloud account is temporarily unavailable. Try again later.`

#### Scenario: Restricted account
- **WHEN** iCloud reports the account as restricted
- **THEN** the message is `This device cannot access the iCloud account.`

#### Scenario: Invitation outcome before any home arrives
- **WHEN** no home has arrived and an invitation was accepted or refused
- **THEN** the message is the sync details message, for example `Invitation accepted. Waiting for your household to arrive.`, followed by the iCloud failure sentence if there is one

#### Scenario: Previous account store still open
- **WHEN** the account changed and the previous account's store could not be closed
- **THEN** the message is `The previous account store could not be closed. Relaunch Shopping to retry.`

#### Scenario: Store cannot open
- **WHEN** the saved store cannot be opened for a reason that has no account message
- **THEN** the message is `Saved shopping data could not be opened. Relaunch Shopping to retry; your data is retained.`

#### Scenario: Account changed during setup
- **WHEN** the account check reports a different account from the saved binding
- **THEN** the message is `Your iCloud account changed. Reconnect before opening a personal cart.`

#### Scenario: First read fails
- **WHEN** the first read after launch throws
- **THEN** the screen shows `Groceries unavailable`, the error and `Try again`, and no alert
