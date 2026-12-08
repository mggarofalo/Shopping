## MODIFIED Requirements

### Requirement: Number of matches
A single exact match SHALL be added without a question. A single match that equals the spoken name only in part SHALL first ask `Did you mean <name>?`; confirming SHALL add it, declining SHALL add nothing. More than 20 matches SHALL fail with `Several catalog items match. Please try a more specific item name.`

#### Scenario: One exact match
- **WHEN** the only matching catalog item is `Milk` and the user asks to add `milk`
- **THEN** `Milk` is added without a question

#### Scenario: One substring match
- **WHEN** the only matching catalog item is `Oat milk` and the user asks to add `milk`
- **THEN** Siri asks `Did you mean Oat milk?`, and `Oat milk` is added only if the user confirms

#### Scenario: Declined partial match
- **WHEN** the only matching catalog item is `Rice`, the user asks to add `ice` and answers no to `Did you mean Rice?`
- **THEN** nothing is added

#### Scenario: Too many matches
- **WHEN** 21 catalog items contain the spoken name and none equals it
- **THEN** the action fails with `Several catalog items match. Please try a more specific item name.` and adds nothing
