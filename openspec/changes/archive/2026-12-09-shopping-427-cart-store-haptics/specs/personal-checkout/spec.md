## ADDED Requirements

### Requirement: Checkout haptic
A confirmed checkout that purchased at least one entry SHALL play a success haptic with its result toast. A checkout that purchased nothing SHALL play none.

#### Scenario: Checkout succeeds
- **WHEN** the user confirms a checkout and all captures are accepted
- **THEN** the device plays a success haptic
