## MODIFIED Requirements

### Requirement: Where the summary is read
On grocery rows the full summary SHALL stay in the row's VoiceOver value; Catalog rows read it in their label (catalog). `Add to Groceries` rows use the Catalog row summary (add-to-groceries); Siri has its own form (siri-actions).

#### Scenario: Where the summary is read
- **WHEN** VoiceOver focuses a grocery row
- **THEN** the full store summary is in the row's value
