## ADDED Requirements

### Requirement: Search and the category filter only narrow
Search text and the category filter SHALL only remove items from the store-eligible set and SHALL NOT add any.

#### Scenario: Search elsewhere
- **WHEN** `Costco` is selected, `Fish` is restricted to `Whole Foods`, and I search for `Fish`
- **THEN** `Fish` is not shown

#### Scenario: Category filter
- **WHEN** `Costco` is selected, the category filter is `Dairy`, and the eligible items are `Milk` (Dairy) and `Apples` (Produce)
- **THEN** only `Milk` is shown

## REMOVED Requirements

### Requirement: Filters only narrow
**Reason**: Urgency is removed, and a requirement that loses a scenario is restated under a new name.
**Migration**: See `Search and the category filter only narrow`.
