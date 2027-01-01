## MODIFIED Requirements

### Requirement: Take an item out of my cart
The shopper SHALL be able to take an item out of their cart with one tap on its row in In my cart. The tap SHALL do nothing else, and the row SHALL leave In my cart at once. The item SHALL return to my list unchanged.

#### Scenario: Uncart
- **WHEN** I tap `Milk` in In my cart
- **THEN** `Milk` is no longer in In my cart and is back on my list with the same quantity and note
