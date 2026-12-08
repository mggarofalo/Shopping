## MODIFIED Requirements

### Requirement: Management haptics
A successful save, archive, restore, category undo or batch archive or restore SHALL play a success haptic. A completed delete, delete-or-archive confirmation, category merge or delete-by-moving, or a refused category undo SHALL play a warning haptic. The `Add store` and `Add category` sheets and reorders SHALL play none.

#### Scenario: Delete feedback
- **WHEN** the user confirms `Delete store`
- **THEN** the device plays a warning haptic
