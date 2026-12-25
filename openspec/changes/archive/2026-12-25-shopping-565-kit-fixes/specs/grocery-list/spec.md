## MODIFIED Requirements

### Requirement: Removing from the list empties carts
Removing an item from the list SHALL also take it out of every member's cart, including a cart that holds it after `Buy anyway`. No member SHALL be shown `Already purchased` for an item that was removed and not bought.

#### Scenario: Removed while in Alex's cart
- **WHEN** `Milk` is in Alex's cart and I remove `Milk` from the list
- **THEN** `Milk` is in no cart and Alex sees no `Already purchased` notice for it

#### Scenario: Removed after Buy anyway
- **WHEN** Alex bought `Milk`, it was listed again, I chose `Buy anyway`, and Alex removes `Milk` from the list
- **THEN** `Milk` is not in my cart
