## MODIFIED Requirements

### Requirement: Undo only restores matching groceries
`Undo this purchase` SHALL restore a purchased grocery only when no replacement occurrence supersedes it, no earlier undo of the same checkout restored it, the shopper's cart edits for it are exactly those captured, and its demand evidence still equals the capture. A restored grocery SHALL return to My cart and stop counting as fulfilled by that checkout.

#### Scenario: Undo after replacement
- **WHEN** the user checks out `Milk` and `Bread`, `Milk` is added again, and the user undoes the purchase
- **THEN** only `Bread` returns to My cart and the toast reads `Restored 1 item; left 1 unchanged. Other shoppers’ purchases and newer requests are retained.`

#### Scenario: Partial undo
- **WHEN** a checkout of `Milk` and `Eggs` is undone after `Milk`'s quantity was changed
- **THEN** only `Eggs` is restored, `Eggs` is marked `Undone`, and the checkout still offers `Undo this purchase`

### Requirement: Undo result toast
After an undo, a toast SHALL read `Restored <restored> items; left <unchanged> unchanged. Other shoppers’ purchases and newer requests are retained.` (`Restored 1 item` for one), followed by ` Saved undo awaiting home processing.` when the retraction cannot be published yet. `<unchanged>` SHALL count the checkout's accepted groceries that neither this undo nor an earlier undo of it restored. It SHALL use the success style only when nothing was unchanged or pending.

#### Scenario: Undo while held
- **WHEN** the shopper undoes a purchase while the home cannot be updated
- **THEN** the notice toast ends with ` Saved undo awaiting home processing.` and the item is back in My cart

#### Scenario: Repeat undo after a partial undo
- **WHEN** an undo of `Milk` and `Eggs` restored only `Eggs` because `Milk` changed, and the shopper taps `Undo this purchase` again
- **THEN** the toast reads `Restored 0 items; left 1 unchanged. Other shoppers’ purchases and newer requests are retained.`
