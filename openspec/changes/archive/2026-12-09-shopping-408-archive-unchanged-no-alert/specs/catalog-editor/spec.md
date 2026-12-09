## MODIFIED Requirements

### Requirement: Archive and restore from the editor
An existing item SHALL offer `Archive item` or `Restore item` (`shopping.catalog.archive`) with `Archiving hides this catalog item. Groceries already on your list stay there.` Archive and Restore SHALL apply at once when the form has no edits, and otherwise confirm with `Archive this catalog item?` or `Restore this catalog item?`.

#### Scenario: Immediate restore
- **WHEN** the user restores an archived item without editing the form
- **THEN** the item is restored at once

#### Scenario: Immediate archive
- **WHEN** the user archives an item without editing the form
- **THEN** the item is archived at once, with no alert, and the editor closes

### Requirement: Archive confirmation
Both alerts SHALL say `Current groceries and saved purchase rules are preserved. Unsaved edits in this form will be discarded.` with the action (`shopping.catalog.confirmArchiveState`) and `Keep editing`. A completed archive or restore SHALL close the editor, even when another home was opened while it ran.

#### Scenario: Archive from the editor
- **WHEN** the user edits the form, taps `Archive item` and confirms
- **THEN** the item is archived without the unsaved form edits and the editor closes

#### Scenario: Home changed during the archive
- **WHEN** the user confirms `Archive item` and another home is opened before the archive finishes
- **THEN** the item is archived and the editor closes
