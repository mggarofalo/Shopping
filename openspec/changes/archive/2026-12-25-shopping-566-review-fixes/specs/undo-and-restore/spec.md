## ADDED Requirements

### Requirement: Undo names the change
The Undo control SHALL show what it will undo where there is room, and SHALL always say it to VoiceOver.

#### Scenario: Undo names the change
- **WHEN** I add `Milk`
- **THEN** the Undo control reads `Add Milk`

### Requirement: One undo step for one edit
Everything saved from the listed item's editor at once SHALL be one undo step. Stepping one item's quantity several times in a row in my cart SHALL be one undo step.

#### Scenario: Editor save undone at once
- **WHEN** `Oat milk` is listed with no category or quantity, I set category `Dairy` and quantity 2 in its editor, save, and undo once
- **THEN** `Oat milk` is listed under `Uncategorized` with no quantity

#### Scenario: Quantity steps undone at once
- **WHEN** `Eggs` is in my cart with quantity 12, I step its quantity up three times, and undo once
- **THEN** `Eggs` has quantity 12
