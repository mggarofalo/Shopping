## MODIFIED Requirements

### Requirement: Item card actions
A cart row's card SHALL offer `Remove from your cart` (identifier `watch.item.remove`). The card of a grocery row that can be added SHALL keep an `Add to cart` button at the bottom (identifier `watch.item.add`, label `Add to your cart`). While the row is saving, the bottom SHALL instead show its save state (identifier `watch.item.add.pending`).

#### Scenario: Saving
- **WHEN** the card's row has a save pending
- **THEN** the bottom reads `Saving cart…`

#### Scenario: Unconfirmed add
- **WHEN** the card's add, quantity change or removal is unconfirmed
- **THEN** the bottom reads `Update unconfirmed`
