## REMOVED Requirements

### Requirement: One ambiguous need blocks the list read
**Reason**: One duplicated record hid every grocery until the owner's device repaired it (SHOPPING-349).
**Migration**: Replaced by "Ambiguous needs are left out of the list read".

## ADDED Requirements

### Requirement: Ambiguous needs are left out of the list read
The grocery projection SHALL leave out every outstanding active need that has the all-zero UUID or shares its UUID with another such need, and SHALL return the remaining needs, their store counts and the shareable store list. Commands on the ambiguous need SHALL still fail with `invalidOccurrenceIdentity`.

#### Scenario: Duplicate hidden, others listed
- **WHEN** two imported needs share one UUID and a third need is valid
- **THEN** the read returns only the third need and Groceries lists it

#### Scenario: Mutation stays strict
- **WHEN** the shopper edits the duplicated need
- **THEN** the edit fails with `invalidOccurrenceIdentity` and neither copy changes
