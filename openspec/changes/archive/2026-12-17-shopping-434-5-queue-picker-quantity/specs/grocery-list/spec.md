## MODIFIED Requirements

### Requirement: Quick quantity editor
Tapping a row's `N×` (`shopping.checklist.quantity.edit.<need id>`, labelled `Edit quantity for <name>`) SHALL open a `Quantity` sheet with the item name (`shopping.quantity.itemName`), a numeric field (placeholder `Optional`, `shopping.quantity.input`), `Clear quantity` (`shopping.quantity.clear`), `Cancel` (`shopping.quantity.cancel`) and `Done` (`shopping.quantity.save`).

#### Scenario: Concurrent change
- **WHEN** another device edits the need while the quantity sheet is open
- **THEN** the footer reads `This item changed. Reopen quantity to use the latest value.` and `Done` is disabled

#### Scenario: Clear quantity
- **WHEN** the user clears the field and taps `Done`
- **THEN** the row no longer shows a quantity

#### Scenario: Grocery leaves the list while its quantity sheet is open
- **WHEN** another shopper removes `Eggs` while its quantity sheet is open
- **THEN** the sheet stays open, the footer reads `This item changed. Reopen quantity to use the latest value.` and `Done` is disabled

### Requirement: One Groceries sheet at a time
The Add, editor, filters, share, category-fill, store picker and quantity sheets SHALL be presented one at a time. A request for the same kind of sheet SHALL replace it in place; a request for another kind SHALL wait until the current sheet has closed. A one-time editor requested from Add to Groceries SHALL open right after that sheet closes, before other queued sheets. Only the latest waiting request SHALL be kept; an earlier waiting request SHALL be dropped.

#### Scenario: Editor after Add sheet
- **WHEN** the user taps `Add One-Time Item` in Add to Groceries
- **THEN** the Add sheet closes and then the one-time editor opens

#### Scenario: Editor waits for the quantity sheet
- **WHEN** the quantity sheet for `Eggs` is open and Catalog's `View` asks Groceries to show `Milk`
- **THEN** the quantity sheet stays open, and `Milk`'s editor opens after it closes

#### Scenario: Share waits for the store picker
- **WHEN** a store share is waiting for a read and the user opens the store picker before the read publishes
- **THEN** the picker stays open, and the share opens after it closes

#### Scenario: Picking another store drops a waiting share
- **WHEN** a store share is waiting behind the store picker and the user picks another store
- **THEN** the picker closes and the share for the previous store does not open
