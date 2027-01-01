# cart-and-checkout Specification

## Purpose

Covers each shopper's cart and checkout. A cart belongs to one shopper across that shopper's devices and is visible to the rest of the Home. Checkout means "delete carted items": it takes what I bought off the list. The app keeps no purchase history.

## Requirements

### Requirement: Move an item to my cart
The shopper SHALL be able to move a listed item to their cart with one action on its row. Carting SHALL take the whole listed item, not part of its quantity. The item SHALL leave my list and appear in In my cart with its quantity, notes and store summary.

#### Scenario: Cart from the list
- **WHEN** I cart `Milk`, listed with quantity 2
- **THEN** `Milk` is no longer on my list and In my cart shows `Milk` with quantity 2

### Requirement: Take an item out of my cart
The shopper SHALL be able to take an item out of their cart with one tap on its row in In my cart. The tap SHALL do nothing else, and the row SHALL leave In my cart at once. The item SHALL return to my list unchanged.

#### Scenario: Uncart
- **WHEN** I tap `Milk` in In my cart
- **THEN** `Milk` is no longer in In my cart and is back on my list with the same quantity and note

### Requirement: My cart follows me
My cart SHALL be the same on every device signed in as me, including my Watch, once they have synced.

#### Scenario: Phone to Watch
- **WHEN** I cart `Milk` on my iPhone and then raise my Watch while it is online
- **THEN** the Watch shows `Milk` in my cart

### Requirement: Other shoppers' carts are visible and not editable
An item in another member's cart SHALL stay on my list and show that member's name as having it in their cart. The app SHALL offer no control that adds to, removes from or checks out another member's cart.

#### Scenario: Alex carts Milk
- **WHEN** Alex carts `Milk`
- **THEN** `Milk` stays on my list, marked as in Alex's cart, and I can still cart it myself

### Requirement: In my cart view
In my cart SHALL list my carted items grouped by category in Settings order, with the same rows, store selection, filters and search as the list. It SHALL show the store selection and the filters that narrow it, with the same controls as the list. With carted items all hidden by the store, search or filters, it SHALL say nothing matches and offer one control that resets them.

#### Scenario: Grouped
- **WHEN** my cart holds `Butter` (Dairy) and `Apples` (Produce) and Settings orders `Produce` before `Dairy`
- **THEN** In my cart shows `Apples` under `Produce` above `Butter` under `Dairy`

#### Scenario: Filter shown in the cart
- **WHEN** my cart holds only `Apples` (Produce), I set the category filter to `Dairy` on the list and open In my cart
- **THEN** In my cart shows the category filter set to `Dairy`, says nothing matches and offers a reset, and tapping reset shows my carted items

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

### Requirement: Already purchased notice
When an item in my cart has been checked out by another member, or was checked out and listed again since I carted it, my cart entry SHALL stay and SHALL show `Already purchased by <name>` with that member's typed name, offering `Remove` and `Buy anyway`. The notice SHALL be the only place the app shows who bought an item.

#### Scenario: Partner bought it
- **WHEN** `Milk` is in my cart and in Alex's, and Alex checks out
- **THEN** `Milk` is off the list, stays in my cart, and shows `Already purchased by Alex` with `Remove` and `Buy anyway`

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

### Requirement: Checkout never removes a newer listing unasked
An entry still showing the Already purchased notice at checkout SHALL leave my cart without taking the item off the list.

#### Scenario: Unanswered notice
- **WHEN** Alex bought `Milk`, someone listed `Milk` again, and I check out without answering the notice
- **THEN** my cart is empty and `Milk` is still on the list

### Requirement: No purchase history
The app SHALL NOT offer any list, count or log of past purchases. After a checkout, the only trace SHALL be the Already purchased notice for members who still hold the item, and the Undo offered in In my cart right after it.

#### Scenario: Nothing to browse
- **WHEN** I have checked out many times
- **THEN** no screen in the app lists what was bought or when

### Requirement: Buy anyway while the item is off the list
Choosing `Buy anyway` for an item that nobody has listed again SHALL keep it in my cart without the notice and SHALL NOT put it back on the list. If it is still off the list at my checkout, that checkout SHALL only take it out of my cart.

#### Scenario: Not relisted
- **WHEN** Alex bought `Milk`, nobody listed it again, I choose `Buy anyway` and check out
- **THEN** `Milk` stays in my cart without the notice until I check out, my cart is then empty, and `Milk` was never back on the list
