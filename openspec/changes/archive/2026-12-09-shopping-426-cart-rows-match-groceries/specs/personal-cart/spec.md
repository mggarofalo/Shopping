## MODIFIED Requirements

### Requirement: My cart rows and grouping
My cart SHALL group entries by category in Settings order, then archived categories, then categories the home no longer has, then `Uncategorized`; within a group, Urgent entries first, then by name. A row SHALL show what the grocery's Groceries row shows, with the cart's `N×`; a grocery no longer in the home shows its saved details. Rows SHALL have identifier `shopping.personalCart.item.<grocery UUID>` and open the `Cart item` sheet.

#### Scenario: Grouping
- **WHEN** my cart holds `Milk` (Dairy), `Apples` and `Bananas` (Produce, before Dairy in Settings) and a one-time `Batteries` with no category
- **THEN** My cart shows Produce with `Apples` then `Bananas`, then Dairy with `Milk`, then `Uncategorized` with `Batteries`

#### Scenario: Urgent first
- **WHEN** Produce holds `Apples` (Normal) and `Bananas` (Urgent) in my cart
- **THEN** `Bananas` is listed before `Apples`

#### Scenario: Same content as Groceries
- **WHEN** Costco is selected in Groceries and my cart holds an urgent `Granola` for Sam, Costco only, requested 4 and carted with quantity 2
- **THEN** its My cart row reads `Granola (Sam)` with the urgent symbol, the closed padlock, `Costco` and `2×`

#### Scenario: Grocery gone
- **WHEN** the grocery behind a cart entry was deleted
- **THEN** the row shows the entry's saved name, urgency and purchase rules, without a person or store symbol
