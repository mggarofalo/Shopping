## MODIFIED Requirements

### Requirement: Feedback after a save
After an add or edit, the app SHALL wait until the editor or Add sheet has closed, the saved need is visible and a list read requested after that has published, and SHALL decide whether current filters hide the need from that read. A plain add or edit that stays visible SHALL show no toast. A failed read or a home or list change SHALL drop the feedback.

#### Scenario: Category move
- **WHEN** the user edits `Yogurt` from Dairy to Snacks
- **THEN** the toast reads `Yogurt moved to Snacks.`

#### Scenario: Moved to no category
- **WHEN** an edit moves a grocery to no category, or to a category that is no longer active
- **THEN** the toast reads `<name> moved to Uncategorized.`

#### Scenario: Hidden by filters
- **WHEN** `Urgent only` is on and the user adds a Normal one-time item
- **THEN** a notice reads `Saved to groceries. Current filters hide this item.` with `Show all` (`shopping.grocery.showAll`)

#### Scenario: Moved and hidden
- **WHEN** an edit changes the category and the current filters now hide the grocery
- **THEN** the notice reads `<name> moved to <category>. Current filters hide this item.` with `Show all`

#### Scenario: Decided from the new read
- **WHEN** Costco is selected, the user edits `Milk` to be bought only at Publix, and the saved change reaches the screen before the next list read finishes
- **THEN** no feedback appears until that read publishes, and the notice then says `Current filters hide this item`
