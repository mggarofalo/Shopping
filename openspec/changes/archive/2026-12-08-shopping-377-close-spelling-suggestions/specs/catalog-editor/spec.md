## MODIFIED Requirements

### Requirement: Existing items while typing
While the typed name differs from the edited item's saved name, the editor SHALL list `Existing items`, archived ones included, whose name contains the text, then up to 5 active items whose names are close spellings of it (the grocery editor's fuzzy rule), as `Edit <name>` or `Edit <name> (archived)`. Choosing one SHALL replace the form with that item's saved values and edit it instead.

#### Scenario: Switch to the existing item
- **WHEN** a new item's name is `Oat` and the user taps `Edit Oat Milk`
- **THEN** the editor is titled `Edit catalog item` and shows `Oat Milk`'s saved details

#### Scenario: Misspelled new name
- **WHEN** `Banana` is saved and a new item's name is `Bananna`
- **THEN** `Existing items` lists `Edit Banana`, and Save stays enabled
