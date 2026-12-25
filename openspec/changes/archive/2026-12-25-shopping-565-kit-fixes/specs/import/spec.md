## MODIFIED Requirements

### Requirement: A restriction with no store stays a restriction
An item the old app held as restricted with no store SHALL arrive restricted, with the store summary `Unknown store`. It SHALL NOT arrive as `Any store`. No store's name SHALL make such an item buyable at that store.

#### Scenario: Restricted to nothing
- **WHEN** the old app had `Honey` restricted and with no store
- **THEN** after import `Honey` ends with `Unknown store` and is not shown when `Costco` is selected

#### Scenario: A store named Missing
- **WHEN** `Honey` arrived restricted to `Unknown store` and I add a store named `Missing`
- **THEN** `Honey` still ends with `Unknown store`, is not shown when `Missing` is selected, and `Missing` can be deleted
