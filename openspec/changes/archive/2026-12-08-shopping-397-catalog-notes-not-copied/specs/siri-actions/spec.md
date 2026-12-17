## MODIFIED Requirements

### Requirement: Add replies
A successful add SHALL create one grocery with the catalog item's name, empty purchase notes, `Normal` urgency, no quantity and no person, and SHALL reply `Added <name> to your grocery list.` An item that already has a grocery on the list, including one in a cart, SHALL reply `<name> is already on your grocery list.` and change nothing. The reply SHALL follow the saved result. An item whose earlier grocery has been recorded as purchased for the home SHALL get a new grocery.

#### Scenario: New grocery
- **WHEN** the user asks to add `Rice`, which has catalog notes `Brown` and is not on the list
- **THEN** a grocery `Rice` with empty notes is saved, the item keeps `Brown`, and Siri replies `Added Rice to your grocery list.`

#### Scenario: Item in a cart
- **WHEN** `Milk` is in the cart with quantity 4 and marked `Urgent`, and the user asks to add `milk`
- **THEN** Siri replies `Milk is already on your grocery list.` and the quantity, urgency, notes and cart state stay as they were
