## MODIFIED Requirements

### Requirement: History shows unpublished work
A checkout SHALL count as published once its receipts and those of every undo of it are recorded as written. Otherwise it is not sent when the home was deleted on this account or a loss of access (a leave or a removal) was recorded after that work was saved, and pending or held in every other case. My purchases SHALL show `Saved purchase awaiting home processing` for a pending or held checkout, and the not-sent copy (see "Not sent copy") for a not-sent one.

#### Scenario: Pending publication
- **WHEN** a checkout was made offline
- **THEN** its history section shows `Saved purchase awaiting home processing`

#### Scenario: Published later
- **WHEN** the shopper's access is verified and the outbox publishes the receipt
- **THEN** the message disappears from that section

#### Scenario: Deleted home
- **WHEN** a checkout was not yet published when the owner deleted the home on this account
- **THEN** its section shows the not-sent copy instead of `Saved purchase awaiting home processing`

#### Scenario: Read-only home
- **WHEN** a checkout is held because the home became read-only
- **THEN** its section shows `Saved purchase awaiting home processing`

### Requirement: Not sent copy
A not-sent checkout's section SHALL show `Not sent: <cause> Your purchase is kept on this device.`, where the cause is `this Home was deleted.`, `you left this Home after this purchase.` when every later loss was a leave, or otherwise `you lost access to this Home after this purchase.` When the checkout was published and only an undo of it is not sent, it SHALL show `Undo not sent: <cause> Your undo is kept on this device.`, with `this undo` in place of `this purchase`.

#### Scenario: Deleted home copy
- **WHEN** a checkout was not yet published when the owner deleted the home on this account
- **THEN** its section shows `Not sent: this Home was deleted. Your purchase is kept on this device.`

#### Scenario: Left after the purchase
- **WHEN** the shopper leaves the home before an offline checkout was published
- **THEN** its section shows `Not sent: you left this Home after this purchase. Your purchase is kept on this device.`

#### Scenario: Removed after the purchase
- **WHEN** the shopper's access was revoked before an offline checkout was published, and the shopper later rejoins
- **THEN** its section shows `Not sent: you lost access to this Home after this purchase. Your purchase is kept on this device.`

#### Scenario: Only the undo is unsent
- **WHEN** a published checkout is undone offline and the shopper's access is then revoked
- **THEN** its section shows `Undo not sent: you lost access to this Home after this undo. Your undo is kept on this device.`
