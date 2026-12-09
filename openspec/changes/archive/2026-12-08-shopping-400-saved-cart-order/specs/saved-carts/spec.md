## MODIFIED Requirements

### Requirement: Saved carts list
The `Saved carts` list SHALL show one row per home with a cart icon, the home's label and a summary: its first three entry titles in Finder order, joined by `, `, or `Purchase history` when the cart has no entries (including a home where I only added and removed entries). Rows SHALL be ordered by home label in Finder order, then home UUID and list UUID. Each row's accessibility label SHALL be `Saved personal cart, <home label>, <summary>`. A read failure SHALL show its error text.

#### Scenario: Summary
- **WHEN** a saved cart holds `Tea`, `Milk`, `Eggs` and `Bread`
- **THEN** its row summary reads `Bread, Eggs, Milk`, on every launch

#### Scenario: Row order
- **WHEN** I have saved carts in `Household` and `Apartment`
- **THEN** the `Apartment` row is listed above the `Household` row

#### Scenario: History only
- **WHEN** a saved cart has no entries but has a past checkout
- **THEN** its row summary reads `Purchase history`
