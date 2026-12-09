## MODIFIED Requirements

### Requirement: Store summary text
Rows SHALL summarise purchase rules in one line: `Unresolved purchase rules` for an unresolved identity or a restricted item with no store names to show; `Any store`, followed by any explicit store names, for an item that allows any store; otherwise the store names. Names SHALL sort as Finder does, ignoring case and with numbers in numeric order, ties broken by code point; an archived store SHALL read `<name> (archived)`. Rows SHALL NOT show `Needs store`.

#### Scenario: Archived store in the summary
- **WHEN** an item is restricted to Costco, which is archived
- **THEN** its row reads `Costco (archived)`

#### Scenario: Any store with saved stores
- **WHEN** an item is `Any store` and also names Publix and Costco
- **THEN** its row reads `Any store, Costco, Publix`

#### Scenario: Lowercase store name
- **WHEN** an item is restricted to Costco and aldi
- **THEN** its row reads `aldi, Costco`
