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

#### Scenario: In cart filter changes while its quantity sheet is open
- **WHEN** a quantity sheet is open in In cart and the grocery stops matching In cart's filters, or In cart's list read fails
- **THEN** the footer does not say the item changed and `Done` stays enabled
