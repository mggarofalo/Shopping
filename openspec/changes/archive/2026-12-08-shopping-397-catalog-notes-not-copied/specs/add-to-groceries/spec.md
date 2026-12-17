## MODIFIED Requirements

### Requirement: Choosing an item
Choosing an item with no active grocery SHALL add one with empty purchase notes, urgency `Normal` and the chosen person, and close the sheet; the item's own notes stay on the item. Choosing an item that has one SHALL close the sheet and open that grocery in its editor without creating a second.

#### Scenario: Existing grocery focused
- **WHEN** the user chooses `Milk`, which is already on the list
- **THEN** the sheet closes and the existing `Milk` grocery opens in the editor

#### Scenario: Item changed meanwhile
- **WHEN** another device renamed the item before the tap was applied
- **THEN** the alert says `The household or selected details changed. Review your draft and try again.`
