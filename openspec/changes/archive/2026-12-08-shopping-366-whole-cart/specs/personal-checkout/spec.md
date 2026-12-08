## MODIFIED Requirements

### Requirement: Check out button
With personal carts set up, `My cart` SHALL show a bottom-toolbar button `Check out (N)` (identifier `shopping.personalCart.checkout`), where N counts the cart entries matching My cart's search text; the Groceries store, store filters, category and Urgent filter do not narrow it. Entries with an Already purchased notice SHALL be counted and captured. The button SHALL be hidden when no entry is visible.

#### Scenario: Count follows the view
- **WHEN** My cart has 3 entries and the search text matches only `Eggs`
- **THEN** the button reads `Check out (1)` and tapping it captures only `Eggs`

#### Scenario: Empty view
- **WHEN** the last visible entry is checked out
- **THEN** My cart shows `Your cart is empty in this view` and the Check out button is no longer shown
