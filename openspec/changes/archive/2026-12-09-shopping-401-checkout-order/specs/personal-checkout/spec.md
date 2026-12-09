## MODIFIED Requirements

### Requirement: Check out sheet
The `Check out` sheet SHALL show, in order: `<count> items` (`1 item` for one); one row per captured entry, in My cart's displayed order, with its title and, when set, its quantity; and the footnote `Only these captured items will be checked out. Changed items are kept for review.` It SHALL NOT name a store. `Cancel` SHALL dismiss it without writing anything.

#### Scenario: Sheet content
- **WHEN** the user taps `Check out (2)` with Costco selected in Groceries and `Milk` (quantity 2) and `Bread` (no quantity) visible
- **THEN** the sheet titled `Check out` shows `2 items`, the rows `Bread` and `Milk 2`, and the footnote

#### Scenario: Same order as My cart
- **WHEN** My cart shows Produce with `Apples` and `Bananas`, then Dairy with `Yogurt`, and the user taps `Check out (3)`
- **THEN** the sheet lists `Apples`, `Bananas`, `Yogurt`

#### Scenario: All stores
- **WHEN** no store is selected and the user taps `Check out (1)`
- **THEN** the sheet's first line reads `1 item`
