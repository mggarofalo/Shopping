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

#### Scenario: Store cannot open
- **WHEN** the saved store cannot be opened for a reason that has no account message
- **THEN** the message is `Saved shopping data could not be opened. Relaunch Shopping to retry; your data is retained.`

#### Scenario: Account changed during setup
- **WHEN** the account check reports a different account from the saved binding
- **THEN** the message is `Your iCloud account changed. Reconnect before opening a personal cart.`

#### Scenario: First read fails
- **WHEN** the first read after launch throws
- **THEN** the screen shows `Groceries unavailable`, the error and `Try again`, and no alert

### Requirement: Failed reads keep the screen
A failed reread after groceries were shown SHALL leave the screen in place and show the alert `Couldn’t update Shopping` from watch-cart.

#### Scenario: Failed reads keep the screen
- **WHEN** a reread fails after groceries were shown
- **THEN** the groceries stay and the alert `Couldn’t update Shopping` shows the error

### Requirement: Store selection
The Watch SHALL list the home's active stores in Settings order in a `Stores` screen. With no valid selected store it SHALL show `Stores` as its main screen and SHALL NOT show an all-stores list. The selected store SHALL be saved per account, SHALL survive relaunch, and the saved file SHALL be rewritten only when the choice changes. Saving it SHALL be best effort: a failed write SHALL NOT fail the read, and the next read SHALL try again.

#### Scenario: Choosing a store
- **WHEN** the shopper taps a store in `Stores`
- **THEN** the Watch shows that store's groceries and closes the chooser

#### Scenario: Selected store archived
- **WHEN** the selected store is archived on another device
- **THEN** the Watch shows `Stores` instead of a list

#### Scenario: No active stores
- **WHEN** the home has no active store
- **THEN** `Stores` reads `No stores available`

#### Scenario: Cart without a store
- **WHEN** no store is selected and the cart has entries
- **THEN** `Stores` offers `Your cart`, which lists every cart entry, and `Recently cleared`

#### Scenario: Cart links with a store selected
- **WHEN** a store is selected and `In cart` would list at least one entry for it
- **THEN** `Stores` offers `Your cart`; `Recently cleared` is offered whether or not the cart is empty

#### Scenario: Saved choice cannot be written
- **WHEN** the selected-store file cannot be written
- **THEN** the read still shows the groceries, and a later read writes the choice once the file can be written
