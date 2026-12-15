## MODIFIED Requirements

### Requirement: Unavailable cart entries
A cart row that cannot be bought SHALL state one reason, SHALL still allow Remove and quantity changes, and SHALL NOT be checked out. When several reasons apply, the first matching scenario below, in order, SHALL win.

#### Scenario: Home does not accept changes
- **WHEN** the shopper's access to the home is read-only
- **THEN** the card says `Household changes are unavailable. You can still remove your saved cart items.`

#### Scenario: Unresolved rules
- **WHEN** the entry's purchase rules are unresolved, whether or not one of its stores is active
- **THEN** the card says `Purchase rules are unavailable. Remove this saved entry or wait for synchronization.`

#### Scenario: No active store
- **WHEN** the entry's rules are resolved, it is not Any store, and none of its stores is active
- **THEN** the card says `No eligible store is available. You can remove this saved entry.`

#### Scenario: Household list unreadable
- **WHEN** the household list cannot be read, so whether the need is still listed is unknown
- **THEN** the card says `The household list could not be read. Your saved cart entry is retained.` and does not say the item is gone

#### Scenario: Need gone
- **WHEN** the need has left the household list and there is no purchase notice
- **THEN** the card says `This item is no longer on the household list.`
