# purchase-history Specification

## Purpose

Covers what a shopper can see and undo after a personal checkout on iPhone: the `My purchases` screen, publication status, `Undo this purchase` and its rules, and why a household retraction never refills a private cart. Checkout itself and the outbox that publishes undo retractions are in `personal-checkout`; the Watch's `Recently cleared` screen is in `watch-cart`; legacy clear history is in `legacy-cart`.

## Requirements

### Requirement: Opening My purchases
With personal carts set up, `Recently cleared` on Groceries SHALL open `My purchases` for the selected home and list. A saved cart from another home SHALL offer a `My purchases` toolbar link for that home and list. The screen SHALL refresh its data when it appears.

#### Scenario: From Groceries
- **WHEN** personal carts are set up and the user taps `Recently cleared`
- **THEN** the `My purchases` screen opens

### Requirement: Purchase history list
`My purchases` SHALL list the shopper's own checkouts for that home and list that accepted at least one grocery, newest first, one section per checkout headed by its date in the long date style. Each section SHALL list the titles of the accepted groceries in the order the capture stored them, which is not defined, marking each restored one `Undone`. The screen SHALL show `No purchases yet` when there are no such checkouts.

#### Scenario: Two checkouts
- **WHEN** the shopper checked out `Milk` yesterday and `Bread` today
- **THEN** the `Bread` section is listed above the `Milk` section

#### Scenario: Checkout with nothing accepted
- **WHEN** every capture of a checkout was skipped
- **THEN** My purchases does not list that checkout, and the toast `Checked out 0 items. Kept 3 changed items.` was the only report of it

### Requirement: Undo button state
A section SHALL end with `Purchase undone` when the checkout accepted at least one grocery and every accepted grocery was restored, and with the button `Undo this purchase` otherwise. The button SHALL be disabled while its undo runs.

#### Scenario: Undo survives relaunch
- **WHEN** the shopper checks out `Granola`, relaunches the app, opens `Recently cleared` and taps `Undo this purchase`
- **THEN** the section shows `Purchase undone` and `Granola` is back in My cart

### Requirement: Earlier cleared groceries link
`My purchases` SHALL show `Earlier cleared groceries` (identifier `shopping.personalCart.earlierHistory`) while the selected home and list have a valid clear operation (unique ID, same home and store): from a legacy checkout, or from any row `Remove`, including removals after personal carts were set up. It SHALL open the legacy `Recently cleared` list, which is where such a removal is restored. grocery-list, grocery-needs and legacy-cart refer to this rule.

#### Scenario: Legacy history after setup
- **WHEN** the home had cleared groceries before personal carts were set up
- **THEN** My purchases shows `Earlier cleared groceries`, and tapping it opens `Recently cleared`

#### Scenario: Removal after setup
- **WHEN** personal carts are set up and the user removes `Bread` from Groceries with `Remove`
- **THEN** My purchases shows `Earlier cleared groceries`, and `Bread` can be restored from `Recently cleared`

### Requirement: History shows unpublished work
A checkout SHALL count as published once its receipts and those of every undo of it are recorded as written. Otherwise it is not sent when the home was deleted on this account, a loss of access was recorded after that work was saved, or the work was saved with no membership grant after a recorded loss; and pending or held otherwise. My purchases SHALL show `Saved purchase awaiting home processing` for pending or held work, and the not-sent copy otherwise.

#### Scenario: Pending publication
- **WHEN** a checkout was made offline
- **THEN** its history section shows `Saved purchase awaiting home processing`

#### Scenario: Published later
- **WHEN** the shopper's access is verified and the outbox publishes the receipt
- **THEN** the message disappears from that section

#### Scenario: Deleted home
- **WHEN** a checkout was not yet published when the owner deleted the home on this account
- **THEN** its section shows the not-sent copy instead of `Saved purchase awaiting home processing`

#### Scenario: Saved without access
- **WHEN** a checkout was saved after the shopper's access was revoked, and the shopper later rejoins
- **THEN** its section shows the not-sent copy instead of `Saved purchase awaiting home processing`

#### Scenario: Read-only home
- **WHEN** a checkout is held because the home became read-only
- **THEN** its section shows `Saved purchase awaiting home processing`

### Requirement: Undo only restores matching groceries
`Undo this purchase` SHALL restore a purchased grocery only when no replacement occurrence supersedes it, no earlier undo of the same checkout restored it, the shopper's cart edits for it are exactly those captured, and its demand evidence still equals the capture. A restored grocery SHALL return to My cart and stop counting as fulfilled by that checkout.

#### Scenario: Undo after replacement
- **WHEN** the user checks out `Milk` and `Bread`, `Milk` is added again, and the user undoes the purchase
- **THEN** only `Bread` returns to My cart and the toast reads `Restored 1 item; left 1 unchanged. Other shoppers’ purchases and newer requests are retained.`

#### Scenario: Partial undo
- **WHEN** a checkout of `Milk` and `Eggs` is undone after `Milk`'s quantity was changed
- **THEN** only `Eggs` is restored, `Eggs` is marked `Undone`, and the checkout still offers `Undo this purchase`

### Requirement: Restores are rechecked on every read
The match SHALL be checked again on every read: a later demand edit or a replacement occurrence SHALL hide the restored entry again as purchased.

#### Scenario: Restores are rechecked on every read
- **WHEN** after an undo returned `Milk` to My cart, someone changes `Milk`'s quantity
- **THEN** `Milk` leaves My cart again as purchased

### Requirement: Undo keeps other purchases and requests
An undo SHALL work only on the shopper's own checkouts and SHALL never create a grocery or catalog item, revive a superseded grocery, or cancel another shopper's receipt. Every undo SHALL save a private restore record, even when nothing is restored.

#### Scenario: Another shopper also bought it
- **WHEN** Alice and Bob both bought `Milk` and Alice undoes her purchase
- **THEN** `Milk` returns to Alice's cart with an `Already purchased` notice for Bob's receipt and stays off the Groceries list

### Requirement: Undo result toast
After an undo, a toast SHALL read `Restored <restored> items; left <unchanged> unchanged. Other shoppers’ purchases and newer requests are retained.` (`Restored 1 item` for one), followed by ` Saved undo awaiting home processing.` when the retraction cannot be published yet. `<unchanged>` SHALL count the checkout's accepted groceries that neither this undo nor an earlier undo of it restored. It SHALL use the success style only when nothing was unchanged or pending.

#### Scenario: Undo while held
- **WHEN** the shopper undoes a purchase while the home cannot be updated
- **THEN** the notice toast ends with ` Saved undo awaiting home processing.` and the item is back in My cart

#### Scenario: Repeat undo after a partial undo
- **WHEN** an undo of `Milk` and `Eggs` restored only `Eggs` because `Milk` changed, and the shopper taps `Undo this purchase` again
- **THEN** the toast reads `Restored 0 items; left 1 unchanged. Other shoppers’ purchases and newer requests are retained.`

### Requirement: Undo errors
A failed undo SHALL show the alert `Couldn’t undo purchase` with the error's message and an `OK` button, and SHALL change nothing.

#### Scenario: Account changed
- **WHEN** the iCloud account changes and the user taps `Undo this purchase`
- **THEN** the alert `Couldn’t undo purchase` reads `Your account changed. Reopen your cart after account setup.`

### Requirement: Shared retractions never restore a private cart
A household retraction SHALL only stop its receipts from fulfilling demand or showing as notices; it SHALL never put an entry back into any shopper's private cart. Only the owner's private restore record SHALL. Missing presence records SHALL never remove an entry from a cart. The shopper's own restored purchase SHALL stop showing as a notice as soon as the restore is saved.

#### Scenario: Shared retraction
- **WHEN** a household retraction arrives for a purchase
- **THEN** it never puts anything back into a private cart

#### Scenario: Retraction not yet published
- **WHEN** the shopper undoes a purchase offline
- **THEN** the restored entry shows no `Already purchased` notice from that purchase

### Requirement: Not sent copy
A not-sent checkout SHALL show `Not sent: <cause> Your purchase is kept on this device.` The cause is `this Home was deleted.`; else `this purchase was saved while you had no access to this Home.`; else `you left this Home after this purchase.` when every later loss was a leave; else `you lost access to this Home after this purchase.` When only an undo is not sent, it SHALL show `Undo not sent: <cause> Your undo is kept on this device.`, with `undo` for `purchase`.

#### Scenario: Deleted home copy
- **WHEN** a checkout was not yet published when the owner deleted the home on this account
- **THEN** its section shows `Not sent: this Home was deleted. Your purchase is kept on this device.`

#### Scenario: Saved without access copy
- **WHEN** a checkout was saved after the shopper's access was revoked, and the shopper later rejoins
- **THEN** its section shows `Not sent: this purchase was saved while you had no access to this Home. Your purchase is kept on this device.`

#### Scenario: Left after the purchase
- **WHEN** the shopper leaves the home before an offline checkout was published
- **THEN** its section shows `Not sent: you left this Home after this purchase. Your purchase is kept on this device.`

#### Scenario: Removed after the purchase
- **WHEN** the shopper's access was revoked before an offline checkout was published, and the shopper later rejoins
- **THEN** its section shows `Not sent: you lost access to this Home after this purchase. Your purchase is kept on this device.`

#### Scenario: Only the undo is unsent
- **WHEN** a published checkout is undone offline and the shopper's access is then revoked
- **THEN** its section shows `Undo not sent: you lost access to this Home after this undo. Your undo is kept on this device.`
