## ADDED Requirements

### Requirement: Row contents
A Watch row SHALL show the item's name and its quantity when set. Under the name it SHALL show, when the item has them, its notes, its person, the members who have it in their carts and, for an item restricted to stores, the names of those stores. A row SHALL NOT show a padlock. The Watch SHALL NOT need a further screen to show an item's details.

#### Scenario: Restricted item on the Watch
- **WHEN** `Paper towels` is restricted to `Costco` alone and is listed with quantity 2
- **THEN** its Watch row shows `Paper towels`, the quantity 2 and `Costco`, and no padlock

#### Scenario: In another member's cart
- **WHEN** Alex has `Milk` in their cart
- **THEN** the `Milk` row on my Watch says it is in Alex's cart

## MODIFIED Requirements

### Requirement: Cart and uncart
The shopper SHALL be able to move an item to their cart with one tap on its row in the Watch's list, and take it out again with one tap on its row in the Watch's cart. Both SHALL show at once on the Watch and reach the shopper's iPhone and the other members through sync.

#### Scenario: Cart on the Watch
- **WHEN** I tap `Milk` in the list on my Watch
- **THEN** `Milk` moves to my cart on the Watch at once and, after sync, on my iPhone

#### Scenario: Uncart on the Watch
- **WHEN** I tap `Milk` in my cart on my Watch
- **THEN** `Milk` is back on the Watch's list at once

### Requirement: Check out and undo
The Watch's cart SHALL offer `Check out` with the number of items it will take off the list, hidden when that number is 0, with the same effect as on the iPhone. Right after a checkout the Watch's cart SHALL offer one Undo control, shown as an icon, until I make another change or leave the cart. The Watch SHALL NOT show an Undo control anywhere else.

#### Scenario: Check out and undo on the Watch
- **WHEN** I check out on my Watch and then undo on my Watch
- **THEN** the items are back in my cart

#### Scenario: Undo goes when I leave
- **WHEN** I check out on my Watch, go back to the list and open my cart again
- **THEN** no Undo control is shown

## REMOVED Requirements

### Requirement: Rows
**Reason**: The padlock is dropped and a row shows every detail, so no item screen is needed. A requirement that loses a scenario is restated under a new name.
**Migration**: See `Row contents`.
