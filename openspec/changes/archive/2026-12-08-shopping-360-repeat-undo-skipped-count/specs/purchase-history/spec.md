## MODIFIED Requirements

### Requirement: Undo result toast
After an undo, a toast SHALL read `Restored <restored> items; left <unchanged> unchanged. Other shoppers’ purchases and newer requests are retained.`, followed by ` Saved undo awaiting home processing.` when the retraction cannot be published yet. `<unchanged>` SHALL count the checkout's accepted groceries that neither this undo nor an earlier undo of it restored. It SHALL use the success style only when nothing was unchanged or pending.

#### Scenario: Undo while held
- **WHEN** the shopper undoes a purchase while the home cannot be updated
- **THEN** the notice toast ends with ` Saved undo awaiting home processing.` and the item is back in My cart

#### Scenario: Repeat undo after a partial undo
- **WHEN** an undo of `Milk` and `Eggs` restored only `Eggs` because `Milk` changed, and the shopper taps `Undo this purchase` again
- **THEN** the toast reads `Restored 0 items; left 1 unchanged. Other shoppers’ purchases and newer requests are retained.`
