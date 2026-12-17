## MODIFIED Requirements

### Requirement: Decision conflicts
Once one decision is recorded, the other SHALL fail; repeating the same decision SHALL be harmless. A claim SHALL fail when the grocery is no longer active, and an entry claimed by another account SHALL NOT be claimed or discarded. Each conflict SHALL say what happened.

#### Scenario: Discard after claim
- **WHEN** an entry was claimed, for example on another device, and a discard for it is attempted
- **THEN** it fails with `This entry was already claimed.`

#### Scenario: Claim after discard
- **WHEN** an entry was discarded on this device and a claim for it is attempted
- **THEN** it fails with `This entry's old cart status was already discarded.`

#### Scenario: Grocery gone
- **WHEN** the user claims an entry whose grocery was archived
- **THEN** it fails with `This item is no longer available. Your saved cart is retained.`

#### Scenario: Claimed by another account
- **WHEN** the user claims or discards an entry another account already claimed
- **THEN** it fails with `Another shopper already claimed this entry.`

### Requirement: Old cart entries screen
`Review old cart entries` SHALL open `Old cart entries`, which says `Claim your old cart entries or discard their cart status.` and lists pending entries by title. Each SHALL show its title, `Quantity: <n>` when it had one and `One-time item` for a one-time grocery, with `Claim as mine` and `Discard old cart status`, disabled while its decision saves. A failed decision SHALL show the alert `Couldn’t update entry` with the error and reload the pending entries.

#### Scenario: Review screen
- **WHEN** the user opens `Old cart entries`
- **THEN** it says `Claim your old cart entries or discard their cart status.` and each entry offers `Claim as mine` and `Discard old cart status`, or the screen shows `No old cart entries to review`

#### Scenario: Loading and failure
- **WHEN** the pending entries are still being read, or the read fails
- **THEN** the screen shows `Loading old cart entries…`, or `Couldn’t load old cart entries` with the error and `Try again`

#### Scenario: Decided elsewhere
- **WHEN** the user discards an entry that another device already claimed
- **THEN** the alert says `This entry was already claimed.` and the entry leaves the list
