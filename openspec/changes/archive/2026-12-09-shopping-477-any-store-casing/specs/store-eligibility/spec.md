## MODIFIED Requirements

### Requirement: Store summary text
Rows SHALL summarise purchase rules in one line: `Unresolved purchase rules` for an unresolved identity or a restricted item with no store names to show; `Any store`, followed by any explicit store names, for an item that allows any store; otherwise the store names. Names SHALL be sorted in plain string order, which is case-sensitive and includes the suffix, and an archived store SHALL read `<name> (archived)`. Rows SHALL NOT show `Needs store`.

#### Scenario: Archived store in the summary
- **WHEN** an item is restricted to Costco, which is archived
- **THEN** its row reads `Costco (archived)`

#### Scenario: Any store with saved stores
- **WHEN** an item is `Any store` and also names Publix and Costco
- **THEN** its row reads `Any store, Costco, Publix`

### Requirement: Store summary truncation
When the full summary does not fit, the row SHALL show the leading store names that fit in full, then the number omitted as `+N`, adding `(includes archived)` when an omitted store is archived. `Any store` SHALL always stay first when it applies.

#### Scenario: Narrow row
- **WHEN** an item names Aldi, Costco and Publix and only one name fits
- **THEN** the row reads `Aldi, +2`

#### Scenario: Archived name omitted
- **WHEN** an item names Aldi and the archived Costco and only one name fits
- **THEN** the row reads `Aldi, +1 (includes archived)`
