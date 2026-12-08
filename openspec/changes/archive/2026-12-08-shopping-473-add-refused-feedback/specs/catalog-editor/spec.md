## MODIFIED Requirements

### Requirement: Save and add to list
The editor SHALL offer `Save and Add to List` (`shopping.catalog.saveAndAddToList`), disabled when Save would be, or when the item is archived. From the Catalog tab it SHALL save, then add the item and show the toast `Added 1.` with `View`, or, when the item already has a grocery, show the toast `Already on list 1.` and open that grocery in Groceries without creating another.

#### Scenario: Already needed
- **WHEN** the user taps `Save and Add to List` for an item already on the list
- **THEN** the item is saved, no second grocery is created, the toast reads `Already on list 1.` and Groceries opens the existing grocery

#### Scenario: Add fails after save
- **WHEN** the save succeeds but the add fails
- **THEN** the editor stays open on the saved item with `Saved to Catalog, but couldn’t add to the list. <reason>`, where the reason is `The catalog item or household is no longer available.`, `The catalog item could not be added.` or `The existing grocery could not be opened.`

#### Scenario: Add refused after save
- **WHEN** the save succeeds but the item is no longer available, has been archived, or is not available for the selected store when the add is captured
- **THEN** nothing is added, no success haptic plays, and the editor stays open on the saved item with `Saved to Catalog, but couldn’t add to the list. <reason>`, where the reason is `This catalog item is no longer available.`, `Restore this catalog item before adding it.` or `This item is not available for the selected store.`
