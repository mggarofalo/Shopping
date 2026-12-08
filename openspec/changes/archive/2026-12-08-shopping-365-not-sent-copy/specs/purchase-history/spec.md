## MODIFIED Requirements

### Requirement: History shows unpublished work
A checkout SHALL count as published once its receipts and those of every undo of it are recorded as written. Otherwise it is not sent when the home was deleted on this account or a home leave was recorded after that work was saved, and pending or held in every other case. My purchases SHALL show `Saved purchase awaiting home processing` in the section of a pending or held checkout, and the not-sent copy (see "Not sent copy") for a not-sent one.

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

## ADDED Requirements

### Requirement: Not sent copy
A not-sent checkout's section SHALL show `Not sent: this Home was deleted. Your purchase is kept on this device.` when the home was deleted, and otherwise `Not sent: you left this Home after this purchase. Your purchase is kept on this device.`

#### Scenario: Deleted home copy
- **WHEN** a checkout was not yet published when the owner deleted the home on this account
- **THEN** its section shows `Not sent: this Home was deleted. Your purchase is kept on this device.`

#### Scenario: Left after the purchase
- **WHEN** the shopper's access was revoked before an offline checkout was published, and the shopper later rejoins
- **THEN** its section shows `Not sent: you left this Home after this purchase. Your purchase is kept on this device.`
