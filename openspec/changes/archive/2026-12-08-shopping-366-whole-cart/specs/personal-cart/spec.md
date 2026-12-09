## MODIFIED Requirements

### Requirement: My cart screen
`In cart (N)` on Groceries SHALL open a screen titled `My cart`, where N counts all my cart entries. My cart SHALL list every entry, whatever the Groceries store, store filters, category and Urgent filter; only its search field (prompt `Search groceries`, shared with Groceries) narrows it. It SHALL show the read-only home label when home-lifecycle's Read-only home context shows it (a saved cart shows `Saved cart home` instead), hide the tab bar, and refresh after every Core Data save.

#### Scenario: Empty view
- **WHEN** the cart has been read and no entry matches the search text
- **THEN** My cart shows `Your cart is empty in this view` and no Check out button

#### Scenario: Count follows filters
- **WHEN** my cart holds `Milk` (Any store) and `Soap` (only `Costco`) and the selected store is `Safeway`
- **THEN** Groceries shows `In cart (2)` and My cart lists `Milk` and `Soap`

#### Scenario: Category and Urgent filters
- **WHEN** Groceries filters to the Dairy category with Urgent only, and my cart holds a Normal `Soap` in Household
- **THEN** My cart still lists `Soap`
