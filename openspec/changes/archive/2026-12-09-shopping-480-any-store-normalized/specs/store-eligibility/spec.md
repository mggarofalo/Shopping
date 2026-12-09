## MODIFIED Requirements

### Requirement: Purchase rules
Every catalog item and one-time grocery SHALL carry purchase rules: an `Any store` flag and a set of explicit stores. They SHALL record where the household is willing to buy an item, not what a retailer stocks. An item's active stores SHALL be its explicit stores that are active in the home. A resolved item SHALL allow any store when `Any store` is set or it has no explicit stores. Every catalog item save SHALL store `Any store` on when the item has no explicit stores.

#### Scenario: No explicit stores
- **WHEN** an older saved item has `Any store` off and no explicit stores
- **THEN** it is treated as `Any store`

#### Scenario: Save with no stores
- **WHEN** the Catalog editor saves an item with `Any store` off and no stores, or a one-time grocery with no stores is remembered as a new item
- **THEN** the saved item has `Any store` on
