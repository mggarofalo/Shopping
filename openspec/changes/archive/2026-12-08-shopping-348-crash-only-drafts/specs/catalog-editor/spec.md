## MODIFIED Requirements

### Requirement: Catalog editor drafts
The catalog editor SHALL keep one draft per item it was opened for, and one shared draft for all new items, saved on every change, and restore it when that editor opens again from the same values (`editor-drafts`).

#### Scenario: Draft after relaunch
- **WHEN** the user edits an item's notes, the app is quit, and the editor is opened again for that item
- **THEN** the edited notes are restored

#### Scenario: Swiped-away new item returns
- **WHEN** the user types `Apples` in a new item, swipes the editor away and taps `Create “Pears”` in `Add to Groceries`
- **THEN** the editor opens with `Pears`
