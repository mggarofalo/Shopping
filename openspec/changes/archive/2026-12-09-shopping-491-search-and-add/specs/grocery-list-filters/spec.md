## ADDED Requirements

### Requirement: Add stays reachable while searching
While the Groceries search is active, the navigation bar SHALL keep its title and buttons, including `Add item` (`shopping.addGrocery`), so the user can open Add to Groceries with the search text.

#### Scenario: Add while searching
- **WHEN** the user types `gran` in `Search groceries`
- **THEN** `Add item` is still shown and tapping it opens Add to Groceries with `gran` in its search field
