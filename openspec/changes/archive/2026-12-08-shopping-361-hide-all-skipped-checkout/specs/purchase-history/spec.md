## MODIFIED Requirements

### Requirement: Purchase history list
`My purchases` SHALL list the shopper's own checkouts for that home and list that accepted at least one grocery, newest first, one section per checkout headed by its date in the long date style. Each section SHALL list the titles of the accepted groceries in the order the capture stored them, which is not defined, marking each restored one `Undone`. The screen SHALL show `No purchases yet` when there are no such checkouts.

#### Scenario: Two checkouts
- **WHEN** the shopper checked out `Milk` yesterday and `Bread` today
- **THEN** the `Bread` section is listed above the `Milk` section

#### Scenario: Checkout with nothing accepted
- **WHEN** every capture of a checkout was skipped
- **THEN** My purchases does not list that checkout, and the toast `Checked out 0 items. Kept 3 changed items.` was the only report of it
