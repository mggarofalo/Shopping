## MODIFIED Requirements

### Requirement: Management screens
The `Stores`, `Categories` and `People` screens SHALL list only the current home's records, and none while the home's grocery list is unreadable: active ones in display order, then, when any exist, an `Archived` section whose rows show `Archived`. Tapping a row outside selection mode SHALL open rename.

#### Scenario: Archived section
- **WHEN** a home has active Costco and archived Publix
- **THEN** Stores lists Costco, then an `Archived` section with Publix marked `Archived`

#### Scenario: Empty screen
- **WHEN** a home has no people
- **THEN** People shows an empty list, `Select` is disabled and the add button is enabled

#### Scenario: Unreadable home
- **WHEN** the home's grocery list becomes unreadable while People is open
- **THEN** People lists no rows and Add and Select are disabled

### Requirement: Row actions
Each row SHALL offer trailing swipe actions Archive or Restore, and Delete, with no full swipe, disabled while the home is unreadable. Its context menu SHALL offer `Select`, Archive or Restore, and Delete; category rows SHALL also offer `Merge Into`. A row action SHALL do nothing when the home is unreadable or the record is no longer listed. Identifiers SHALL be `shopping.<stores|categories|people>.archive.<UUID>`, `.delete.<UUID>` and, for the context `Select`, `.contextSelect.<UUID>`.

#### Scenario: Swipe an archived store
- **WHEN** the user swipes an archived store row
- **THEN** the actions are Restore and Delete

#### Scenario: Stale person row
- **WHEN** the home becomes unreadable while a person's swipe actions are showing
- **THEN** Archive and Delete are disabled and nothing is written
