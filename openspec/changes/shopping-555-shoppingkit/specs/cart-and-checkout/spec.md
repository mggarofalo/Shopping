## ADDED Requirements

### Requirement: Buy anyway while the item is off the list
Choosing `Buy anyway` for an item that nobody has listed again SHALL keep it in my cart without the notice and SHALL NOT put it back on the list. If it is still off the list at my checkout, that checkout SHALL only take it out of my cart.

#### Scenario: Not relisted
- **WHEN** Alex bought `Milk`, nobody listed it again, I choose `Buy anyway` and check out
- **THEN** `Milk` stays in my cart without the notice until I check out, my cart is then empty, and `Milk` was never back on the list
