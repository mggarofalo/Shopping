## MODIFIED Requirements

### Requirement: Decision conflicts
Once one decision is recorded, the other SHALL fail; repeating the same decision SHALL be harmless. A claim SHALL fail when the grocery is no longer active, or, like `Add to cart`, when the home does not permit adding, recording nothing. An entry claimed by another account SHALL NOT be claimed or discarded. Each conflict SHALL say what happened.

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

#### Scenario: Home does not permit adding
- **WHEN** the shopper left the home and taps `Claim as mine`
- **THEN** it fails with the same error as `Add to cart`, the cart is unchanged and the entry stays pending
