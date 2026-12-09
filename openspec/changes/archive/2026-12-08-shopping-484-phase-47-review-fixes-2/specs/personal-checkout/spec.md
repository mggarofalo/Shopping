## MODIFIED Requirements

### Requirement: Check out button
With personal carts set up, `My cart` SHALL show a bottom-toolbar button `Check out (N)` (identifier `shopping.personalCart.checkout`), where N counts the cart entries matching My cart's search text; the Groceries store, store filters, category and Urgent filter do not narrow it. Every counted entry SHALL be prepared, whatever store Groceries has selected. Entries with an Already purchased notice SHALL be counted and captured. The button SHALL be hidden when no entry is visible.

#### Scenario: Count follows the view
- **WHEN** My cart has 3 entries and the search text matches only `Eggs`
- **THEN** the button reads `Check out (1)` and tapping it captures only `Eggs`

#### Scenario: Empty view
- **WHEN** the last visible entry is checked out
- **THEN** My cart shows `Your cart is empty in this view` and the Check out button is no longer shown

#### Scenario: Groceries store does not limit checkout
- **WHEN** Groceries has `Costco` selected and my cart holds `Milk` (only `Publix`) and `Soap` (Any store)
- **THEN** the button reads `Check out (2)` and the `Check out` sheet captures both

### Requirement: Buy anyway from the Cart item sheet
When a cart entry has a purchase notice, the `Cart item` sheet SHALL offer `Buy anyway`, which SHALL prepare a checkout of that single entry, whatever store Groceries has selected, and present the `Check out` sheet over the item sheet. `Buy anyway` SHALL be disabled while the entry's quantity change is pending or the checkout is being prepared; meanwhile `Done` SHALL be disabled and swipe-to-dismiss blocked.

#### Scenario: Buy anyway opens one capture
- **WHEN** `Granola` shows `Already purchased` in its item sheet and the user taps `Buy anyway`
- **THEN** the `Check out` sheet opens listing only `Granola`, with `Confirm` disabled

#### Scenario: After confirming Buy anyway
- **WHEN** the user confirms that checkout
- **THEN** the `Check out` sheet and the `Cart item` sheet both close, and My cart no longer lists `Granola`

#### Scenario: Cancelling Buy anyway
- **WHEN** the user cancels that `Check out` sheet
- **THEN** the `Cart item` sheet stays open

### Requirement: Prepare a checkout capture
Preparing a checkout SHALL write nothing. For each chosen entry it SHALL capture the entry with its generation, cart edit evidence and purchase notices, the grocery's household demand evidence, purchase-rule evidence and revision. The capture SHALL also record the shopper's current home-membership authority, and no store, and its ID SHALL be the operation ID used to confirm it.

#### Scenario: Capture writes nothing
- **WHEN** My cart shows 3 entries and the user taps `Check out (3)`
- **THEN** the `Check out` sheet lists those 3 entries and the cart, Groceries and purchase history are unchanged

### Requirement: Stale captures are dropped
If the Groceries screen is retired while a capture is being read, the capture SHALL be dropped without showing a sheet or an error. A change of the Groceries store SHALL NOT drop it.

#### Scenario: Store changed while preparing
- **WHEN** the user taps `Check out (3)` and switches the Groceries store from Costco to Target before the capture is read
- **THEN** the `Check out` sheet still opens with the 3 entries

### Requirement: Preparation scope errors
Preparation SHALL also fail as a whole with `The shopping scope changed. Review the cart again.` when the entries span more than one account, home or list, or name one grocery twice; and with `Cart changes are still arriving. Try again after synchronization.` when some of an entry's cart edits from another device have not finished arriving.

#### Scenario: Store archived before preparing
- **WHEN** Costco, selected in Groceries, is archived on another device after My cart last refreshed and before the tapped `Check out (2)` capture is read
- **THEN** the `Check out` sheet opens with both entries

### Requirement: Check out sheet
The `Check out` sheet SHALL show, in order: `<count> items`; one row per captured entry with its title and, when set, its quantity; and the footnote `Only these captured items will be checked out. Changed items are kept for review.` It SHALL NOT name a store. `Cancel` SHALL dismiss it without writing anything.

#### Scenario: Sheet content
- **WHEN** the user taps `Check out (2)` with Costco selected in Groceries and `Milk` (quantity 2) and `Bread` (no quantity) visible
- **THEN** the sheet titled `Check out` shows `2 items`, the rows `Milk 2` and `Bread`, and the footnote

#### Scenario: All stores
- **WHEN** no store is selected and the user taps `Check out (1)`
- **THEN** the sheet's first line reads `1 items`

### Requirement: Preparation skips entries that can't be bought
Preparation SHALL skip, not capture, a chosen entry whose purchase rules are unresolved (`This item’s purchase rules need review. Your cart entry is kept.`) and one with neither a live request nor a notice (`This item is no longer available. Your saved cart is retained.`); it stays in the cart. Preparation SHALL fail with the alert `Couldn’t update cart` when an entry changed since the cart was read, or when every entry is skipped, using the first skip's message.

#### Scenario: One unavailable entry is skipped
- **WHEN** My cart shows `Milk` and `Bread`, and the household removed the `Bread` request while nobody purchased it
- **THEN** tapping `Check out (2)` opens the `Check out` sheet with only `Milk` captured, and `Bread` stays in the cart

#### Scenario: Nothing can be bought
- **WHEN** the only entry, `Bread`, has neither a live request nor a notice
- **THEN** no sheet opens and the alert reads `This item is no longer available. Your saved cart is retained.`

#### Scenario: Stale entry
- **WHEN** the Watch changed `Eggs` from quantity 2 to 3 just before the user taps `Check out (3)` on iPhone
- **THEN** no sheet opens and the alert `Couldn’t update cart` reads `This cart entry changed. Review it and try again.`

#### Scenario: Only entry needs its rules reviewed
- **WHEN** the only entry, `Milk`, has a purchase rule naming a store that isn't in this home, so its rules can't be resolved
- **THEN** no sheet opens and the alert reads `This item’s purchase rules need review. Your cart entry is kept.`

### Requirement: Check out sheet names skipped entries
When preparation skipped entries, the `Check out` sheet SHALL show after the captured rows one line per reason, titles in cart order: `Not included: <titles>. They're no longer available and stay in your cart.` and `Not included: <titles>. Their purchase rules need review; they stay in your cart.` The first line's count SHALL count only captured entries.

#### Scenario: Skipped entries are named
- **WHEN** the user taps `Check out (2)` and the `Bread` request was removed
- **THEN** the sheet shows `1 items`, the row `Milk`, and `Not included: Bread. They're no longer available and stay in your cart.`
