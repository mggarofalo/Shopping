## MODIFIED Requirements

### Requirement: Check out
In my cart SHALL offer one `Check out` action showing the number of items it will take off the list, hidden when my cart is empty. Entries showing the Already purchased notice, and entries whose item is off the list, SHALL NOT be counted. Checking out SHALL remove the counted items from the Home's list for every member and empty my cart, and SHALL keep their catalog items. Store selection and filters SHALL NOT limit what is checked out.

#### Scenario: Check out three
- **WHEN** my cart holds 3 items and I tap `Check out (3)`
- **THEN** my cart is empty, none of the 3 is on any member's list, and all 3 are still in the catalog

#### Scenario: Other carts untouched
- **WHEN** I check out while Alex has `Eggs` in their cart and I do not
- **THEN** `Eggs` is still on the list and in Alex's cart

#### Scenario: Notice entries are not counted
- **WHEN** my cart holds `Eggs` and `Milk`, and `Milk` shows `Already purchased by Alex`
- **THEN** the action reads `Check out (1)`

### Requirement: Remove or Buy anyway
`Remove` SHALL take the entry out of my cart and change nothing else. `Buy anyway` SHALL clear the notice and keep the item in my cart as an ordinary entry; if the item is on the list at my checkout, that checkout SHALL take it off. If another member checks the item out after my `Buy anyway`, the notice SHALL show again.

#### Scenario: Remove
- **WHEN** I choose `Remove` on `Milk` showing the notice
- **THEN** `Milk` leaves my cart and the list is unchanged

#### Scenario: Buy anyway after relisting
- **WHEN** Alex bought `Milk`, someone listed `Milk` again, I choose `Buy anyway` and check out
- **THEN** `Milk` is off the list

#### Scenario: Bought again after Buy anyway
- **WHEN** Alex bought `Milk`, someone listed `Milk` again, I choose `Buy anyway`, and Alex checks `Milk` out again
- **THEN** `Milk` in my cart shows `Already purchased by Alex` again
