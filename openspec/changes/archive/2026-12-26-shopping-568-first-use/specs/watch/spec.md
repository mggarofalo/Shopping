## MODIFIED Requirements

### Requirement: List for a chosen store
The Watch SHALL show the Home's list for a store chosen on the Watch, or for all stores, using the same eligibility, category grouping and order as the iPhone. Its store choice SHALL be independent of the iPhone's and remembered on the Watch.

#### Scenario: Same items as the phone
- **WHEN** `Costco` is selected on both my iPhone and my Watch and both are in sync
- **THEN** both show the same items in the same order

### Requirement: Rows
A Watch row SHALL show the item's name, its quantity when set, and the padlock when the chosen store is the only store the item may be bought at. Details that do not fit on the row SHALL be reachable by opening the item.

#### Scenario: Padlock on the Watch
- **WHEN** `Costco` is chosen and `Paper towels` is restricted to `Costco` alone
- **THEN** its Watch row shows the padlock
