## MODIFIED Requirements

### Requirement: History shows unpublished work
A checkout SHALL count as published once its receipts and those of every undo of it are recorded as written. Otherwise it is not sent when the home was deleted on this account, a loss of access was recorded after that work was saved, or the work was saved with no membership grant after a recorded loss; and pending or held otherwise. My purchases SHALL show `Saved purchase awaiting home processing` for pending or held work, and the not-sent copy otherwise.

#### Scenario: Pending publication
- **WHEN** a checkout was made offline
- **THEN** its history section shows `Saved purchase awaiting home processing`

#### Scenario: Published later
- **WHEN** the shopper's access is verified and the outbox publishes the receipt
- **THEN** the message disappears from that section

#### Scenario: Deleted home
- **WHEN** a checkout was not yet published when the owner deleted the home on this account
- **THEN** its section shows the not-sent copy instead of `Saved purchase awaiting home processing`

#### Scenario: Saved without access
- **WHEN** a checkout was saved after the shopper's access was revoked, and the shopper later rejoins
- **THEN** its section shows the not-sent copy instead of `Saved purchase awaiting home processing`

#### Scenario: Read-only home
- **WHEN** the shopper undoes a purchase offline
- **THEN** the restored entry shows no `Already purchased` notice from that purchase

### Requirement: Not sent copy
A not-sent checkout SHALL show `Not sent: <cause> Your purchase is kept on this device.` The cause is `this Home was deleted.`; else `this purchase was saved while you had no access to this Home.`; else `you left this Home after this purchase.` when every later loss was a leave; else `you lost access to this Home after this purchase.` When only an undo is not sent, it SHALL show `Undo not sent: <cause> Your undo is kept on this device.`, with `undo` for `purchase`.

#### Scenario: Deleted home copy
- **WHEN** a checkout was not yet published when the owner deleted the home on this account
- **THEN** its section shows `Not sent: this Home was deleted. Your purchase is kept on this device.`

#### Scenario: Saved without access copy
- **WHEN** a checkout was saved after the shopper's access was revoked, and the shopper later rejoins
- **THEN** its section shows `Not sent: this purchase was saved while you had no access to this Home. Your purchase is kept on this device.`

#### Scenario: Left after the purchase
- **WHEN** the shopper leaves the home before an offline checkout was published
- **THEN** its section shows `Not sent: you left this Home after this purchase. Your purchase is kept on this device.`

#### Scenario: Removed after the purchase
- **WHEN** the shopper's access was revoked before an offline checkout was published, and the shopper later rejoins
- **THEN** its section shows `Not sent: you lost access to this Home after this purchase. Your purchase is kept on this device.`

#### Scenario: Only the undo is unsent
- **WHEN** a published checkout is undone offline and the shopper's access is then revoked
- **THEN** its section shows `Undo not sent: you lost access to this Home after this undo. Your undo is kept on this device.`
