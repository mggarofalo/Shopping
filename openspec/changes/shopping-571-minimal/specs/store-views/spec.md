## MODIFIED Requirements

### Requirement: Store summary
A list, cart or catalog row for an item restricted to stores SHALL end with a store summary: the names of its stores. A row for an item with no store restriction SHALL show no store summary. VoiceOver SHALL read `Any store` for an item with no store restriction, and SHALL read the complete summary even when the visible text is shortened to fit.

#### Scenario: Unrestricted item
- **WHEN** `Milk` has no store restriction
- **THEN** its row shows no store summary and VoiceOver reads `Any store`

#### Scenario: Two stores
- **WHEN** `Coffee` is restricted to `Costco` and `Trader Joe's`
- **THEN** its row ends with both store names
