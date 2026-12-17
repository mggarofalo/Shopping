## MODIFIED Requirements

### Requirement: Check out sheet
The `Check out` sheet SHALL show, in order: `<count> items` (`1 item` for one); one row per captured entry with its title and, when set, its quantity; and the footnote `Only these captured items will be checked out. Changed items are kept for review.` It SHALL NOT name a store. `Cancel` SHALL dismiss it without writing anything.

#### Scenario: Sheet content
- **WHEN** the user taps `Check out (2)` with Costco selected in Groceries and `Milk` (quantity 2) and `Bread` (no quantity) visible
- **THEN** the sheet titled `Check out` shows `2 items`, the rows `Milk 2` and `Bread`, and the footnote

#### Scenario: All stores
- **WHEN** no store is selected and the user taps `Check out (1)`
- **THEN** the sheet's first line reads `1 item`

### Requirement: Check out sheet names skipped entries
When preparation skipped entries, the `Check out` sheet SHALL show after the captured rows one line per reason, titles in cart order: `Not included: <titles>. They're no longer available and stay in your cart.` and `Not included: <titles>. Their purchase rules need review; they stay in your cart.` The first line's count SHALL count only captured entries.

#### Scenario: Skipped entries are named
- **WHEN** the user taps `Check out (2)` and the `Bread` request was removed
- **THEN** the sheet shows `1 item`, the row `Milk`, and `Not included: Bread. They're no longer available and stay in your cart.`

### Requirement: Checkout result toast
After a successful confirmation the sheet SHALL dismiss and a toast SHALL read `Checked out <purchased> items.`, followed by ` Kept <skipped> changed items.` when any capture was skipped, then ` Household sync pending.` when the household cannot be updated yet; a count of one SHALL read `1 item` and `1 changed item`. It SHALL use the success style only when nothing was skipped or pending, and the notice style otherwise. If the Groceries screen was retired meanwhile, no toast SHALL be shown.

#### Scenario: Clean checkout
- **WHEN** all 3 captures are accepted and the household can be updated
- **THEN** the success toast reads `Checked out 3 items.`

#### Scenario: One of two skipped
- **WHEN** one of 2 captures is accepted and the other is skipped
- **THEN** the notice toast reads `Checked out 1 item. Kept 1 changed item.`

#### Scenario: Household not yet updated
- **WHEN** the shopper's access to the home is held, for example read-only or awaiting verification, at checkout
- **THEN** the notice toast ends with ` Household sync pending.`

### Requirement: Confirm checks each capture
On `Confirm`, a capture SHALL be accepted only when its entry still has the same generation and edit evidence, is eligible at the captured store, has every current notice acknowledged, and its grocery's revision, purchase rules (ignoring revision counters) and demand evidence equal the capture, and the captured store is still active. Any other capture SHALL be skipped, not failed, and stay in the cart.

#### Scenario: Request changed after capture
- **WHEN** the household changes `Eggs` from quantity 2 to 3 between `Check out (3)` and `Confirm`
- **THEN** `Eggs` is skipped and stays in the cart, the other two are purchased, and the toast reads `Checked out 2 items. Kept 1 changed item.`

#### Scenario: Purchase rule changed after capture
- **WHEN** `Milk`'s catalog item stops allowing Any store between capture and `Confirm`
- **THEN** `Milk` is skipped

#### Scenario: Unrelated edits
- **WHEN** between capture and `Confirm` a store is renamed, stores are reordered, the item's category changes and that category is removed
- **THEN** every capture is accepted

#### Scenario: New notice after capture
- **WHEN** another shopper's purchase of `Granola` arrives after the sheet was shown without a notice for it
- **THEN** `Granola` is skipped, because the new notice was never acknowledged
