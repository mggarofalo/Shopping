## MODIFIED Requirements

### Requirement: Name editor sheet
Adding or renaming SHALL use a sheet titled `Add store`, `Rename store`, `Add category`, `Rename category`, `Add person` or `Rename person`, with one field titled `Store name`, `Category name` or `Person name`, `Cancel`, and a checkmark labelled `Save store`, `Save category` or `Save person`. Field identifiers SHALL be `shopping.stores.name`, `shopping.categories.name` and `shopping.people.name`. The field SHALL take focus only when adding.

#### Scenario: Save fails
- **WHEN** saving a category fails
- **THEN** the draft stays and the sheet shows the error's description in red

### Requirement: Management errors
A failed save from a name editor SHALL leave the data unchanged and show the error's system description in red in that sheet until the next save or the sheet closes. Any other failed management command SHALL leave the data unchanged and raise an alert titled `Couldn’t update stores`, `Couldn’t update categories` or `Couldn’t update people` with `OK` and the error's description, except a category delete or undo refused because it changed, which shows only the household-metadata toast.

#### Scenario: Stale reorder
- **WHEN** a reorder fails because another device added a store
- **THEN** an alert titled `Couldn’t update stores` appears and the order is unchanged
