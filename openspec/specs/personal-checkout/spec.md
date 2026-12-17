# personal-checkout Specification

## Purpose

Covers checking out a personal cart on iPhone: the `Check out (N)` and `Buy anyway` entry points, the captured preview and its confirmation, how a purchase receipt fulfils shared demand, and the outbox that publishes receipts and retractions to the household after the private save. Undo and the `My purchases` history are in `purchase-history`. The Watch's own checkout screens are in `watch-cart`; Already purchased notices on cart rows and the `Cart item` sheet's other controls are in `personal-cart`; the legacy `Checkout N items` flow is in `legacy-cart`.

## Requirements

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

### Requirement: Check out button enablement
`Check out (N)` SHALL be disabled while a checkout is being prepared and while any visible entry has a pending add, removal or quantity change. Household sync state SHALL NOT disable it. While a checkout is being prepared, My cart SHALL ignore requests to open any other sheet.

#### Scenario: Pending edit
- **WHEN** a visible entry's quantity change is still saving
- **THEN** `Check out (N)` is disabled until the save finishes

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
The `Check out` sheet SHALL show, in order: `<count> items` (`1 item` for one); one row per captured entry, in My cart's displayed order, with its title and, when set, its quantity; and the footnote `Only these captured items will be checked out. Changed items are kept for review.` It SHALL NOT name a store. `Cancel` SHALL dismiss it without writing anything.

#### Scenario: Sheet content
- **WHEN** the user taps `Check out (2)` with Costco selected in Groceries and `Milk` (quantity 2) and `Bread` (no quantity) visible
- **THEN** the sheet titled `Check out` shows `2 items`, the rows `Bread` and `Milk 2`, and the footnote

#### Scenario: Same order as My cart
- **WHEN** My cart shows Produce with `Apples` and `Bananas`, then Dairy with `Yogurt`, and the user taps `Check out (3)`
- **THEN** the sheet lists `Apples`, `Bananas`, `Yogurt`

#### Scenario: All stores
- **WHEN** no store is selected and the user taps `Check out (1)`
- **THEN** the sheet's first line reads `1 item`

### Requirement: Check out sheet while confirming
While a confirmation is running, `Cancel` and `Confirm` SHALL be disabled and swipe-to-dismiss SHALL be blocked. A second tap on `Confirm` SHALL do nothing.

#### Scenario: Confirm in progress
- **WHEN** the user taps `Confirm` and the save has not finished
- **THEN** neither `Cancel` nor a swipe down closes the sheet

### Requirement: Purchase notices need explicit acknowledgement
Each purchase notice on a captured entry SHALL appear as a toggle `Already purchased. Buy anyway`, off by default; the purchaser's name is never known, so it is never shown. `Confirm` SHALL be enabled only when every displayed notice's toggle is on and at least one entry was captured. Confirm SHALL acknowledge only the notices that were displayed.

#### Scenario: Notice must be acknowledged
- **WHEN** a captured entry has an Already purchased notice
- **THEN** `Confirm` stays disabled until its `Already purchased. Buy anyway` toggle is on

#### Scenario: Toggle turned back off
- **WHEN** the user turns the toggle on and then off again
- **THEN** `Confirm` is disabled again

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

### Requirement: Checkout intent is always saved
A confirmed checkout SHALL save one private checkout intent recording the capture, the accepted groceries, the acknowledged notices and the time, even when nothing is accepted.

#### Scenario: Everything skipped
- **WHEN** every capture is skipped
- **THEN** the notice toast reads `Checked out 0 items. Kept 3 changed items.` and the checkout is saved

### Requirement: Confirm failures keep the sheet open
When confirmation fails, nothing SHALL be saved and the sheet SHALL stay open with the error's message in red below the footnote. It SHALL fail with `Your account changed. Reopen your cart after account setup.` when the iCloud account changed, and `The shopping scope changed. Review the cart again.` when home access was lost, restored or restricted since the capture.

#### Scenario: Access lost and regained since capture
- **WHEN** the shopper prepares a checkout, loses access to the home, rejoins it and then taps `Confirm`
- **THEN** the sheet shows `The shopping scope changed. Review the cart again.`, the entry stays in the cart with its quantity, and no purchase appears in My purchases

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

### Requirement: Checkout takes effect locally at once
When the checkout intent is saved, the purchased entries SHALL leave My cart and the purchased groceries SHALL leave the shopper's Groceries list and store counts immediately, before the household receipt is published, and SHALL stay gone after relaunch. Other members SHALL see the grocery fulfilled only after the receipt is published.

#### Scenario: Offline checkout
- **WHEN** the shopper checks out `Granola` offline and relaunches the app
- **THEN** `Granola` is absent from My cart and Groceries, while other household members still see it until the receipt is published

### Requirement: Own fulfilment depends on home access
The shopper's own unpublished checkout SHALL stop hiding its groceries from their Groceries list while their access to the home is revoked or read-only, and SHALL hide them again when the home becomes writable. The checkout itself SHALL be kept.

#### Scenario: Access revoked before publication
- **WHEN** the shopper checks out offline and their access to the home is revoked before the receipt is published
- **THEN** the grocery returns to their Groceries list, and the checkout stays in My purchases marked `Saved purchase awaiting home processing`

#### Scenario: Read-only home
- **WHEN** the shopper checks out while their access to the home is read-only
- **THEN** the grocery stays on their Groceries list until the home is writable, and the receipt is then published once

### Requirement: Fulfilment follows the captured evidence
A purchase receipt SHALL fulfil a grocery only while the grocery's demand evidence and purchase rules (ignoring revision counters) equal those captured. A demand edit, such as a quantity change, or a rule change, such as adding a store or archiving an allowed store, SHALL make it outstanding again in every member's view, in either arrival order. Reverting the change SHALL NOT make the receipt apply again.

#### Scenario: Late rule change
- **WHEN** a purchase-rule change made before checkout arrives after the receipt
- **THEN** the grocery returns to the list

#### Scenario: Quantity edited after purchase
- **WHEN** someone changes a purchased one-time grocery's quantity to 2
- **THEN** the grocery is outstanding again on every member's Groceries list

#### Scenario: Store archived and restored
- **WHEN** a purchased item's only allowed store is archived and then restored
- **THEN** the item stays outstanding

### Requirement: Unrelated edits keep a purchase fulfilled
Store renames and reordering, catalog renames with unchanged purchase rules, item category changes, category merges and category removal SHALL NOT reopen a purchased grocery. A grocery that a replacement occurrence supersedes SHALL count as fulfilled.

#### Scenario: Store renamed after purchase
- **WHEN** a purchased item's store is renamed from `Market` to `Supermarket`
- **THEN** the item stays off every member's Groceries list

### Requirement: Requesting a purchased item again
Re-adding a catalog item whose grocery was purchased and published SHALL create a replacement grocery with a new identity that records the grocery it replaces, inheriting neither the old receipt nor the old cart entry.

#### Scenario: Request re-added after a published purchase
- **WHEN** `Granola` was checked out and published, and someone adds `Granola` again
- **THEN** a new `Granola` grocery appears on the list and My cart does not contain it

#### Scenario: Re-added before publication
- **WHEN** the shopper checks out `Granola` offline and then adds `Granola` again from the catalog
- **THEN** a new `Granola` grocery appears on the list, and the later receipt fulfils only the old one

#### Scenario: Re-added while publication is held
- **WHEN** the shopper's checkout of `Granola` is held because their access is not yet verified, and they tap `Add to list` on `Granola` in Catalog
- **THEN** the same `Granola` grocery returns to their Groceries list, and the later receipt does not fulfil it

### Requirement: Re-adding before publication
When the shopper's own checkout of it is not yet published but may still be published (for example offline, or in an unshared owner home), re-adding SHALL also create a replacement grocery. While that checkout's publication is held, the old grocery is still active for the household, so re-adding SHALL renew it with new demand: it returns to the shopper's Groceries list, keeps its identity, and the held checkout's later receipt SHALL NOT fulfil it.

#### Scenario: Re-adding before publication
- **WHEN** the shopper checks out offline in an unshared home and re-adds the item
- **THEN** a replacement grocery is created

#### Scenario: Suggestion while publication is held
- **WHEN** the shopper's held checkout covers `Milk` and they pick `Milk` from the suggestions in `Add to Groceries`
- **THEN** `Milk` returns to their Groceries list as the same grocery, and no second `Milk` grocery is created

### Requirement: Checkout hides only matching entries
A checkout SHALL hide a cart entry only while the entry's current generation and full edit evidence equal those captured. An unseen quantity edit, or a remove followed by a new add, that arrives later SHALL bring the entry back with its surviving quantity and an `Already purchased` notice from the shopper's own receipt. An unseen removal SHALL keep the entry removed.

#### Scenario: Unseen Watch edit
- **WHEN** the Watch changed an entry's quantity offline before the iPhone checkout synced
- **THEN** the entry reappears with the Watch quantity and an `Already purchased` notice

### Requirement: Publication to the household
Checkout and undo SHALL save their private intent and return without waiting for the household. A background outbox SHALL then write one household purchase receipt per accepted grocery, or one retraction of the restored receipts, followed by a private completion marker. Receipt IDs SHALL derive from the checkout and grocery IDs, so no receipt is written twice.

#### Scenario: Crash after intent
- **WHEN** the app is killed after saving a checkout intent but before publishing
- **THEN** the next launch publishes the receipt exactly once and the purchase stays out of the cart

#### Scenario: Crash before intent
- **WHEN** the app is killed before the checkout intent is saved
- **THEN** after relaunch the entry is still in My cart and My purchases has no new checkout

### Requirement: Empty undo completion
An undo that restored nothing SHALL write no retraction and SHALL be marked complete at once, whatever the home's publication permission, including in a deleted home or under an earlier membership.

#### Scenario: Empty undo completion
- **WHEN** an undo restored nothing in a home that permits publication
- **THEN** it writes no retraction and is marked complete

#### Scenario: Empty undo in a deleted home
- **WHEN** an undo restored nothing after the home was deleted on this account
- **THEN** it writes no retraction and is marked complete

### Requirement: Outbox triggers
An outbox pass SHALL be requested after each checkout and undo; requests SHALL coalesce so that at most one pass waits while another runs. The full outbox, including cart presence, SHALL be retried at launch, when the app returns to the foreground, and when imported history changes home access.

#### Scenario: Retry on foreground
- **WHEN** a receipt could not be published and the user later brings the app to the foreground with the home writable
- **THEN** the receipt is published

### Requirement: Publication failures are isolated
Each checkout, undo and presence update SHALL be published independently, in a stable order, so one failure never blocks the others; failed work SHALL stay in the outbox and be logged. Access failures (permission denied, home unavailable, earlier membership, records still importing) SHALL leave the work held without an error. A household record with the same ID and a different payload SHALL fail as corrupt, and an unreadable outbox SHALL be reported.

#### Scenario: One corrupt checkout
- **WHEN** one pending checkout is corrupt and two others are valid
- **THEN** the two valid receipts are published and the failure is reported

### Requirement: Effects from an earlier membership are not sent
Checkout, undo and presence effects captured under an earlier home membership, or imported from the shopper's other device before this device recorded the home's membership, SHALL be kept privately and SHALL never be published or fulfil household demand, even after the shopper rejoins. Undoing such a checkout SHALL restore the entry privately without a retraction. A checkout made after rejoining SHALL publish normally.

#### Scenario: Rejoin
- **WHEN** a shopper checks out offline, leaves the home, then rejoins it
- **THEN** the earlier checkout stays in My purchases marked `Not sent: you left this Home after this purchase. Your purchase is kept on this device.` and its receipt is never published

#### Scenario: Fresh checkout after rejoin
- **WHEN** that shopper undoes the old checkout and checks the same item out again
- **THEN** only the new checkout's receipt is published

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
- **THEN** the sheet shows `1 item`, the row `Milk`, and `Not included: Bread. They're no longer available and stay in your cart.`

### Requirement: Checkout haptic
A confirmed checkout that purchased at least one entry SHALL play a success haptic with its result toast. A checkout that purchased nothing SHALL play none.

#### Scenario: Checkout succeeds
- **WHEN** the user confirms a checkout and all captures are accepted
- **THEN** the device plays a success haptic
