## MODIFIED Requirements

### Requirement: Identical imported copies are reconciled
On the owner's private iCloud store, the app SHALL delete extra physical copies of a need that share one UUID, keeping the copy with the lowest CloudKit record name, when every attribute and relationship of the copies is equal and each copy has a distinct CloudKit record in one zone. Shared stores and the device-local store SHALL never delete copies this way, and their copies SHALL never leave a reconciliation pending.

#### Scenario: Identical copies
- **WHEN** two identical copies of `Tortilla Chips` are in one zone and sync has settled
- **THEN** one copy remains and Groceries loads again

#### Scenario: Copies still differ
- **WHEN** two copies of one need differ in notes
- **THEN** both copies are kept

#### Scenario: Copies in a shared store
- **WHEN** a participant's shared store holds two copies of one need and a CloudKit import completes
- **THEN** both copies are kept and no further history pass is requested for them
