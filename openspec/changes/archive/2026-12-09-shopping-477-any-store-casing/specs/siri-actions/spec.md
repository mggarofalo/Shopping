## MODIFIED Requirements

### Requirement: Siri purchase-rules subtitle
Purchase rules SHALL read `Any store` for an item that allows any store or has no saved stores, followed by `, ` and its saved store names when it has any; otherwise the saved store names. Names SHALL be sorted in code-point order (so case-sensitively), each archived store followed by ` (archived)`. Unlike list rows, a restricted item with no stores SHALL read `Any store` here, not `Unresolved purchase rules`, with ` (archived)` after an archived store.

#### Scenario: Siri purchase-rules subtitle
- **WHEN** Siri lists `Paper towels`, restricted to `costco` and `Aldi`
- **THEN** its subtitle names `Aldi, costco` in that order

#### Scenario: Any store subtitle
- **WHEN** Siri lists `Milk`, which may be bought at any store
- **THEN** its subtitle reads `Any store`
