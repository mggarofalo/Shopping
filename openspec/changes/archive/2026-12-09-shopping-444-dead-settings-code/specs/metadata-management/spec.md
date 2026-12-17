## MODIFIED Requirements

### Requirement: Selection mode ends on leave or home change
Leaving the screen SHALL clear the selection. A home change SHALL rebuild the screens (app-shell), which ends selection mode and closes any open name editor, delete dialog or batch review. In selection mode a row's context menu SHALL be empty.

#### Scenario: Selection mode ends on leave or home change
- **WHEN** the People rename sheet is open and the user switches home
- **THEN** the sheet closes and selection mode ends
