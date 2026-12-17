# legacy-cart Specification

## Purpose

Covers the device-local cart used before personal carts are set up (personal-cart defines when they are: account mode; the device-local home uses this cart): the In cart screen, Clear carted checkout and its undo, the retirement of those commands once personal carts run, and the explicit review that turns old cart flags into personal cart entries or discards them.

## Requirements

### Requirement: Device-local cart before personal carts
Before personal carts are set up, the cart SHALL be a flag on each shared grocery in the device's store.

#### Scenario: Move to cart in a local home
- **WHEN** a device without personal carts moves `Eggs` to the cart
- **THEN** `Eggs` leaves Groceries and appears in In cart

### Requirement: In cart screen
`In cart (N)` on Groceries SHALL count the carted groceries matching the current Groceries store, filters and search, and SHALL open a screen titled `In cart` with the same store picker but without store counts (each store's accessibility value is `Selected. ` for the selected store and empty otherwise), the same filters, search (prompt `Search groceries`) and read-only home label, grouped by category like Groceries.

#### Scenario: In cart screen
- **WHEN** the user taps `In cart (2)` on Groceries
- **THEN** a screen titled `In cart` opens with the store picker, filters, search and home label

### Requirement: In cart rows
In cart rows SHALL be Groceries rows: the swipe SHALL offer `Remove from cart` and `Remove`, tapping SHALL open the item editor, and quantity changes SHALL save to the grocery. A failed cart or quantity change SHALL show the alert `Couldn’t update groceries in cart` with the error.

#### Scenario: Remove from cart
- **WHEN** the user swipes `Remove from cart` on `Eggs` in In cart
- **THEN** `Eggs` leaves In cart and returns to Groceries

### Requirement: In cart screen states
The In cart screen SHALL show `Loading cart…` (identifier `shopping.cart.loading`) until its first read for the current home and filters finishes, and `Couldn’t load cart` with `Try Again` (identifier `shopping.cart.loadFailed`) if the read fails. An empty result SHALL show `Nothing in cart`, or `No matching cart items` when a store is selected, a filter is active or search text is entered.

#### Scenario: Empty cart
- **WHEN** nothing is carted
- **THEN** In cart shows `Nothing in cart`

#### Scenario: Filters hide the cart
- **WHEN** groceries are carted but the filters hide all of them
- **THEN** In cart shows `No matching cart items` with `Your filters may hide items already in the cart.` and `Reset filters`, which clears the search, store and filters

### Requirement: Cart order stamps
Moving a grocery into the cart SHALL stamp it with the current time, or 1 millisecond after the latest stamp of another carted grocery in the list if that is later. Carting a grocery that is already carted and stamped SHALL keep its stamp. Removing it from the cart SHALL clear the stamp. Every cart move SHALL increase the grocery's revision.

#### Scenario: Clock behind
- **WHEN** the device clock is earlier than the stamp of an already carted grocery and the user carts `Bread`
- **THEN** `Bread`'s stamp is 1 millisecond after that grocery's stamp

### Requirement: Clear carted with a captured preview
While a carted grocery is visible, In cart SHALL show a round checkmark button labelled `Checkout N items` or `Checkout 1 item` (identifier `shopping.checkout.start`), disabled while a capture or confirm runs. Tapping it SHALL capture only the visible carted groceries with their revisions and open a `Checkout` sheet listing them under `Items (N)` in category order.

#### Scenario: Preview lists only visible groceries
- **WHEN** `Milk` and `Soap` are carted, the selected store is `Safeway` and `Soap` is restricted to `Costco`
- **THEN** the button reads `Checkout 1 item` and the sheet lists only `Milk` under `Items (1)`

#### Scenario: Home changed during preview
- **WHEN** the user switches home while the Checkout sheet is open
- **THEN** the sheet says `Return to the household and list where this preview was created to continue.` and confirm is disabled

### Requirement: Clear carted capture validation
A capture SHALL fail if any carted grocery in the list has a duplicate or all-zero UUID, or if any carted grocery it considers has a foreign or duplicate item, store, category or person, even when filters hide it. A failed capture SHALL open no sheet and show the alert `Couldn’t update groceries in cart` with the error.

#### Scenario: Clear carted capture validation
- **WHEN** a carted grocery hidden by filters has a duplicate UUID and the user taps `Checkout 1 item`
- **THEN** no sheet opens and the alert `Couldn’t update groceries in cart` shows the error

### Requirement: Checkout sheet controls
Each preview row SHALL show the title, `One-time` for a one-time grocery and the quantity, with identifier `shopping.checkout.row.<grocery UUID>` and accessibility label `<title>, Quantity <n>, One-time`, omitting missing parts. The sheet SHALL have `Cancel` (identifier `shopping.checkout.cancel`) and a confirm button labelled like the start button (identifier `shopping.checkout.confirm`). While confirming, Cancel and swipe-to-dismiss SHALL be disabled.

#### Scenario: Row label
- **WHEN** the preview lists a one-time `Batteries` with quantity 2
- **THEN** its row is read as `Batteries, Quantity 2, One-time`

### Requirement: Confirm Clear carted
Confirming SHALL clear each captured grocery that is still in the list, still carted and still at its captured revision, skipping the rest, without deleting catalog data. When at least one grocery was cleared, the result toast SHALL offer `Undo` (identifier `shopping.checkout.undo`).

#### Scenario: All cleared
- **WHEN** the user confirms a preview of three groceries that have not changed
- **THEN** all three leave In cart and the toast reads `Checked out 3 items`

#### Scenario: One item
- **WHEN** the user confirms a preview of one grocery that has not changed
- **THEN** the toast reads `Checked out 1 item`

#### Scenario: Change after preview
- **WHEN** one of three previewed groceries is edited on another device before confirm
- **THEN** two are cleared and the toast reads `Checked out 2; skipped 1 changed item` with `Undo`

#### Scenario: Confirm fails
- **WHEN** saving the clear fails
- **THEN** the sheet stays open with a `Couldn’t checkout` section showing the error and `Retry` (identifier `shopping.checkout.retry`)

#### Scenario: Nothing cleared
- **WHEN** every previewed grocery changed before confirm
- **THEN** the toast reads `Checked out 0; skipped 3 changed items` without `Undo`

### Requirement: Clear operations and replays
A clear operation SHALL be recorded only when at least one grocery was cleared, and SHALL hold only the cleared groceries with their captured revisions. Confirming the same capture again SHALL clear nothing more and SHALL report the groceries the first confirmation cleared; a different capture reusing the same operation ID SHALL fail with the scope-changed error.

#### Scenario: Clear operations and replays
- **WHEN** every captured grocery changed before confirm
- **THEN** no operation is recorded and `Recently cleared` lists nothing new

#### Scenario: Partial clear
- **WHEN** a Clear carted captured 3 groceries and cleared 2
- **THEN** its operation holds only the 2 cleared groceries

#### Scenario: Retry after a saved clear
- **WHEN** a clear of 3 groceries saved but the sheet showed an error, and the user taps `Retry`
- **THEN** nothing more is cleared and the toast reads `Checked out 3 items` with `Undo`

### Requirement: Undo Clear carted
Tapping `Undo` on the checkout toast SHALL restore each cleared grocery that has not changed since and has no newer active need for the same catalog item; restored groceries return to In cart. Undo SHALL act only while the same home and list are selected; otherwise it SHALL do nothing and show nothing. A failure SHALL show the alert `Couldn’t update groceries in cart` with the error.

#### Scenario: Full undo
- **WHEN** the user checks out three groceries and taps `Undo` with nothing changed
- **THEN** all three return to In cart and the toast reads `Restored 3 items` (`Restored 1 item` for one)

#### Scenario: Undo after re-add
- **WHEN** the user checks out remembered `Milk` and `Eggs`, adds `Milk` again, then taps `Undo`
- **THEN** only `Eggs` returns to In cart and the toast reads `Restored 1; skipped 1 with newer changes.`

#### Scenario: Nothing to restore
- **WHEN** the user taps `Undo` after every cleared grocery was re-added or already restored
- **THEN** the toast reads `Nothing restored. These groceries were already restored or have newer changes.`

#### Scenario: Toast after a home switch
- **WHEN** the user switches home while the checkout toast is showing
- **THEN** the toast and its `Undo` are gone

### Requirement: Undo after a list change
This check SHALL in practice guard only a list change in the same home, because a home switch rebuilds the tabs and discards the toast (app-shell).

#### Scenario: Undo after a list change
- **WHEN** the selected list changes in the same home and the user taps `Undo`
- **THEN** nothing is restored and no message is shown

### Requirement: Legacy cart commands retire with personal carts
Once a personal cart service runs for a store, every legacy cart command SHALL fail with the `legacyCartRetired` error: carting, uncarting, preparing or confirming Clear carted, and a read filtered by cart status.

#### Scenario: Cart command after setup
- **WHEN** code calls the legacy carting command after personal carts are set up
- **THEN** it fails with `legacyCartRetired` and the grocery is unchanged

### Requirement: Old cart flags become review evidence
After personal carts are set up, the legacy cart flag and stamp SHALL remain untouched: they SHALL NOT hide groceries, SHALL NOT be cleared when the grocery is re-added from Catalog or a suggestion, and SHALL NOT decide a catalog item's status.

#### Scenario: Old flag after setup
- **WHEN** a grocery still has the old cart flag after personal carts are set up
- **THEN** it shows on Groceries like any other outstanding grocery

#### Scenario: Re-add keeps the flag
- **WHEN** the user re-adds a catalog item whose grocery still has the old cart flag after setup
- **THEN** the existing grocery is focused, its flag is unchanged and its old entry is still pending review

### Requirement: Old cart entries are captured for review
Each time the personal store opens, every active grocery with the old cart flag SHALL get one review entry, created only if missing, keyed by source store and grocery, holding its title, old quantity, one-time flag, cart stamp and its last clear's recovery data.

#### Scenario: Unattributed after setup
- **WHEN** a device with three carted groceries sets up personal carts
- **THEN** My cart is empty and `Review old cart entries` lists the three groceries

### Requirement: Review entries carry no owner
No owner SHALL be inferred from the flag, a Person or the device. Decisions already recorded on review entries SHALL be carried into this account's private records: recorded discards always, recorded claims only when this account made them. A capture failure SHALL fail the store open.

#### Scenario: Review entries carry no owner
- **WHEN** an account that did not make a recorded claim opens the personal store
- **THEN** the claim is not carried; recorded discards are

### Requirement: Pending old cart entries
An old cart entry SHALL be pending while it has no decision and its grocery is still active and carted in the selected home. My cart in the selected home SHALL link `Review old cart entries` (identifier `shopping.personalCart.legacyReview`) while any entry is pending.

#### Scenario: Grocery cleared before review
- **WHEN** a grocery with a pending old entry is cleared from the list on another device
- **THEN** its entry no longer appears in `Old cart entries`

### Requirement: Old cart entries screen
`Review old cart entries` SHALL open `Old cart entries`, which says `Claim your old cart entries or discard their cart status.` and lists pending entries by title. Each SHALL show its title, `Quantity: <n>` when it had one and `One-time item` for a one-time grocery, with `Claim as mine` and `Discard old cart status`, disabled while its decision saves. A failed decision SHALL show the alert `Couldn’t update entry` with the error and reload the pending entries.

#### Scenario: Review screen
- **WHEN** the user opens `Old cart entries`
- **THEN** it says `Claim your old cart entries or discard their cart status.` and each entry offers `Claim as mine` and `Discard old cart status`, or the screen shows `No old cart entries to review`

#### Scenario: Loading and failure
- **WHEN** the pending entries are still being read, or the read fails
- **THEN** the screen shows `Loading old cart entries…`, or `Couldn’t load old cart entries` with the error and `Try again`

#### Scenario: Decided elsewhere
- **WHEN** the user discards an entry that another device already claimed
- **THEN** the alert says `This entry was already claimed.` and the entry leaves the list

### Requirement: Claim and discard decisions
`Claim as mine` SHALL add the grocery to the current shopper's cart with the old quantity, unless it is already there, and record the claim for this account. `Discard old cart status` SHALL record the discard without changing the grocery or the catalog. Either decision SHALL remove the entry from the pending list and persist across relaunch. A claim SHALL win over a discard, including across devices.

#### Scenario: Claim
- **WHEN** the user taps `Claim as mine` on an entry with old quantity 2
- **THEN** the grocery enters their cart with quantity 2 and a toast reads `Claimed as mine`

#### Scenario: Discard survives relaunch
- **WHEN** the user discards `Strawberries` and relaunches the app
- **THEN** the toast `Old cart status discarded` was shown, `Strawberries` is not pending review, and it stays on Groceries

#### Scenario: Concurrent decisions
- **WHEN** one device claims an old entry and another discards it offline, then both sync
- **THEN** the entry resolves as claimed

### Requirement: Decision conflicts
Once one decision is recorded, the other SHALL fail; repeating the same decision SHALL be harmless. A claim SHALL fail when the grocery is no longer active, or, like `Add to cart`, when the home does not permit adding, recording nothing. An entry claimed by another account SHALL NOT be claimed or discarded. Each conflict SHALL say what happened.

#### Scenario: Discard after claim
- **WHEN** an entry was claimed, for example on another device, and a discard for it is attempted
- **THEN** it fails with `This entry was already claimed.`

#### Scenario: Claim after discard
- **WHEN** an entry was discarded on this device and a claim for it is attempted
- **THEN** it fails with `This entry's old cart status was already discarded.`

#### Scenario: Grocery gone
- **WHEN** the user claims an entry whose grocery was archived
- **THEN** it fails with `This item is no longer available. Your saved cart is retained.`

#### Scenario: Claimed by another account
- **WHEN** the user claims or discards an entry another account already claimed
- **THEN** it fails with `Another shopper already claimed this entry.`

#### Scenario: Home does not permit adding
- **WHEN** the shopper left the home and taps `Claim as mine`
- **THEN** it fails with the same error as `Add to cart`, the cart is unchanged and the entry stays pending

### Requirement: Earlier clear history stays recoverable
`Old cart entries` SHALL link `Earlier cleared groceries` (identifier `shopping.personalCart.earlierHistory`) to `Recently cleared` under the same rule as `My purchases` (purchase-history Earlier cleared groceries link), including after the last old entry is decided. Restoring them SHALL return demand to the shared list without creating personal cart ownership, and SHALL NOT replace a newer occurrence.

#### Scenario: Restore earlier clear
- **WHEN** the user restores an earlier clear after setting up personal carts
- **THEN** the groceries return to the list and no cart entry is created

#### Scenario: Link after the last decision
- **WHEN** the user discards the last old cart entry
- **THEN** `Earlier cleared groceries` is still shown and opens `Recently cleared`

#### Scenario: Duplicate clear operation
- **WHEN** the only clear operation for the list was imported twice with the same ID
- **THEN** `Earlier cleared groceries` is not shown

### Requirement: Legacy cart haptics
Carting or uncarting a row SHALL play a light haptic, a row `Remove` a warning haptic, and a Clear carted that cleared at least one grocery a success haptic.

#### Scenario: Checkout clears groceries
- **WHEN** a confirmed Clear carted clears two groceries
- **THEN** the device plays a success haptic

### Requirement: A Use iCloud copy creates no review
A `Use iCloud` copy of a device-only home (device-local-home) SHALL carry no old cart flag, so it SHALL create no old cart entry and no `Review old cart entries` link; the local source keeps its flags. Old cart review applies only to groceries already flagged in the store personal carts open.

#### Scenario: Carted grocery copied to iCloud
- **WHEN** a device-only home has `Milk` in its In cart and the user taps `Use iCloud`
- **THEN** the iCloud home lists `Milk` on Groceries, My cart is empty and no `Review old cart entries` link appears

### Requirement: Clear carted Undo waits for the restore
The checkout toast SHALL stay, ignoring further taps on `Undo`, until the restore returns, and close once it returns. If the restore throws, the checkout toast SHALL stay so `Undo` can be tried again, and while In cart is open the alert `Couldn’t update groceries in cart` SHALL show the error.

#### Scenario: Undo failure keeps the toast
- **WHEN** the user taps `Undo` while In cart is open and the restore throws
- **THEN** the alert `Couldn’t update groceries in cart` appears and the checkout toast with `Undo` stays
