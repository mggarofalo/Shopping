## MODIFIED Requirements

### Requirement: Catalog draft records the edited item
The draft SHALL record the item being edited. It SHALL be restored only into an editor opened for that same item; a draft recording another item, for example after `Edit <name>` switched items or `Save and Add to List` saved a new one, SHALL be ignored, so a new-item editor never edits an existing item. A completed archive or restore SHALL also discard it. When drafts are kept and end is in `editor-drafts`.

#### Scenario: Catalog draft records the edited item
- **WHEN** the user opens `Milk`, taps `Edit Oat milk` from the duplicate-name list, the app quits, and the user opens `Milk` again
- **THEN** the editor shows `Milk`'s saved values

#### Scenario: New-item editor after Save and Add
- **WHEN** a new item's `Save and Add to List` saved `Pears`, the app quits, and the user opens a new catalog item
- **THEN** the editor is a new, empty item and Save creates a new item
