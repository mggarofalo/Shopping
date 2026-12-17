## MODIFIED Requirements

### Requirement: Management haptics
A successful save, archive, restore, category undo or batch archive or restore SHALL play a success haptic. A completed delete, delete-or-archive confirmation, category merge or delete-by-moving, or a refused category undo SHALL play a warning haptic. An editor's `Add store` sheet SHALL play a success haptic when it creates or restores a store, and its `Add category` sheet when it creates a category. Choosing an active store and reorders SHALL play none.

#### Scenario: Delete feedback
- **WHEN** the user confirms `Delete store`
- **THEN** the device plays a warning haptic

#### Scenario: Store created from an editor
- **WHEN** the user saves `Costco` in the item editor's `Add store` sheet
- **THEN** the device plays a success haptic and `Costco` is selected

#### Scenario: Category created from an editor
- **WHEN** the user saves `Bakery` in the item editor's `Add category` sheet
- **THEN** the device plays a success haptic and `Bakery` is selected
