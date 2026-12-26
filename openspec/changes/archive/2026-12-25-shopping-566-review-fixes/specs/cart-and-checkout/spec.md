## MODIFIED Requirements

### Requirement: In my cart view
In my cart SHALL list my carted items grouped by category in Settings order, with the same rows, store selection, filters and search as the list. It SHALL show the store selection and the filters that narrow it, with the same controls as the list. With carted items all hidden by the store, search or filters, it SHALL say nothing matches and offer one control that resets them.

#### Scenario: Grouped
- **WHEN** my cart holds `Butter` (Dairy) and `Apples` (Produce) and Settings orders `Produce` before `Dairy`
- **THEN** In my cart shows `Apples` under `Produce` above `Butter` under `Dairy`

#### Scenario: Filter shown in the cart
- **WHEN** my cart holds only Normal items, I turn on the Urgent filter on the list and open In my cart
- **THEN** In my cart shows the Urgent filter turned on, says nothing matches and offers a reset, and tapping reset shows my carted items

### Requirement: Check out
In my cart SHALL offer one `Check out` action showing the number of items it will take off the list, hidden when that number is 0. Entries showing the Already purchased notice, and entries whose item is off the list, SHALL NOT be counted. Checking out SHALL remove the counted items from the Home's list for every member and empty my cart, and SHALL keep their catalog items. Store selection and filters SHALL NOT limit what is checked out.

#### Scenario: Check out three
- **WHEN** my cart holds 3 items and I tap `Check out (3)`
- **THEN** my cart is empty, none of the 3 is on any member's list, and all 3 are still in the catalog

#### Scenario: Other carts untouched
- **WHEN** I check out while Alex has `Eggs` in their cart and I do not
- **THEN** `Eggs` is still on the list and in Alex's cart

#### Scenario: Notice entries are not counted
- **WHEN** my cart holds `Eggs` and `Milk`, and `Milk` shows `Already purchased by Alex`
- **THEN** the action reads `Check out (1)`

#### Scenario: Nothing to take
- **WHEN** my cart holds only `Milk`, and `Milk` shows `Already purchased by Alex`
- **THEN** no `Check out` action is shown
