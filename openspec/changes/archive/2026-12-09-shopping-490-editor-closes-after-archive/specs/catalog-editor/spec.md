## MODIFIED Requirements

### Requirement: Archive confirmation
Both alerts SHALL say `Current groceries and saved purchase rules are preserved. Unsaved edits in this form will be discarded.` with the action (`shopping.catalog.confirmArchiveState`) and `Keep editing`. A completed archive or restore SHALL close the editor, even when another home was opened while it ran.

#### Scenario: Archive from the editor
- **WHEN** the user taps `Archive item` and confirms
- **THEN** the item is archived without the unsaved form edits and the editor closes

#### Scenario: Home changed during the archive
- **WHEN** the user confirms `Archive item` and another home is opened before the archive finishes
- **THEN** the item is archived and the editor closes
