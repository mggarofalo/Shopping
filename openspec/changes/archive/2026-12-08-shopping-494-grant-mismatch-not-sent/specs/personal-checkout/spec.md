## MODIFIED Requirements

### Requirement: Effects from an earlier membership are not sent
Checkout, undo and presence effects captured under an earlier home membership, or imported from the shopper's other device before this device recorded the home's membership, SHALL be kept privately and SHALL never be published or fulfil household demand, even after the shopper rejoins. Undoing such a checkout SHALL restore the entry privately without a retraction. A checkout made after rejoining SHALL publish normally.

#### Scenario: Rejoin
- **WHEN** a shopper checks out offline, leaves the home, then rejoins it
- **THEN** the earlier checkout stays in My purchases marked `Not sent: you left this Home after this purchase. Your purchase is kept on this device.` and its receipt is never published

#### Scenario: Fresh checkout after rejoin
- **WHEN** that shopper undoes the old checkout and checks the same item out again
- **THEN** only the new checkout's receipt is published
