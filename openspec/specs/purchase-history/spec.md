# purchase-history Specification

## Purpose

Covers what a shopper can see and undo after a personal checkout on iPhone: the `My purchases` screen, publication status, `Undo this purchase` and its rules, and why a household retraction never refills a private cart. Checkout itself and the outbox that publishes undo retractions are in `personal-checkout`; the Watch's `Recently cleared` screen is in `watch-app`; legacy clear history is in `legacy-cart`.

## Requirements

### Requirement: Opening My purchases
With personal carts set up, `Recently cleared` on Groceries SHALL open `My purchases` for the selected home and list. A saved cart from another home SHALL offer a `My purchases` toolbar link for that home and list. The screen SHALL refresh its data when it appears.

#### Scenario: From Groceries
- **WHEN** personal carts are set up and the user taps `Recently cleared`
- **THEN** the `My purchases` screen opens

### Requirement: Purchase history list
`My purchases` SHALL list the shopper's own checkouts for that home and list, newest first, one section per checkout headed by its date in the long date style. Each section SHALL list the titles of the accepted groceries in captured order, marking each restored one `Undone`. The screen SHALL show `No purchases yet` when there are no checkouts.

#### Scenario: Two checkouts
- **WHEN** the shopper checked out `Milk` yesterday and `Bread` today
- **THEN** the `Bread` section is listed above the `Milk` section

#### Scenario: Checkout with nothing accepted
- **WHEN** every capture of a checkout was skipped
- **THEN** My purchases still lists that checkout with no item rows and an `Undo this purchase` button

### Requirement: Undo button state
A section SHALL end with `Purchase undone` when the checkout accepted at least one grocery and every accepted grocery was restored, and with the button `Undo this purchase` otherwise. The button SHALL be disabled while its undo runs.

#### Scenario: Undo survives relaunch
- **WHEN** the shopper checks out `Granola`, relaunches the app, opens `Recently cleared` and taps `Undo this purchase`
- **THEN** the section shows `Purchase undone` and `Granola` is back in My cart

### Requirement: Earlier cleared groceries link
`My purchases` SHALL show `Earlier cleared groceries` (identifier `shopping.personalCart.earlierHistory`) when the selected home has legacy clear history; it SHALL open the legacy `Recently cleared` list.

#### Scenario: Legacy history after setup
- **WHEN** the home had cleared groceries before personal carts were set up
- **THEN** My purchases shows `Earlier cleared groceries`, and tapping it opens `Recently cleared`

### Requirement: History shows unpublished work
A checkout SHALL count as published once its receipts and those of every undo of it are recorded as written; otherwise it is pending, or held while lost access or a pending membership verification stops publication. My purchases SHALL show `Saved purchase awaiting home processing` in the section of every pending or held checkout.

#### Scenario: Pending publication
- **WHEN** a checkout was made offline
- **THEN** its history section shows `Saved purchase awaiting home processing`

#### Scenario: Published later
- **WHEN** the shopper's access is verified and the outbox publishes the receipt
- **THEN** the message disappears from that section

### Requirement: Undo only restores matching groceries
`Undo this purchase` SHALL restore a purchased grocery only when no replacement occurrence supersedes it, no earlier undo of the same checkout restored it, the shopper's cart edits for it are exactly those captured, and its demand evidence still equals the capture. A restored grocery SHALL return to My cart and stop counting as fulfilled by that checkout.

#### Scenario: Undo after replacement
- **WHEN** the user checks out `Milk` and `Bread`, `Milk` is added again, and the user undoes the purchase
- **THEN** only `Bread` returns to My cart and the toast reads `Restored 1 items; left 1 unchanged. Other shoppers’ purchases and newer requests are retained.`

#### Scenario: Partial undo
- **WHEN** a checkout of `Milk` and `Eggs` is undone after `Milk`'s quantity was changed
- **THEN** only `Eggs` is restored, `Eggs` is marked `Undone`, and the checkout still offers `Undo this purchase`

### Requirement: Undo keeps other purchases and requests
An undo SHALL work only on the shopper's own checkouts and SHALL never create a grocery or catalog item, revive a superseded grocery, or cancel another shopper's receipt. Every undo SHALL save a private restore record, even when nothing is restored.

#### Scenario: Another shopper also bought it
- **WHEN** Alice and Bob both bought `Milk` and Alice undoes her purchase
- **THEN** `Milk` returns to Alice's cart with an `Already purchased` notice for Bob's receipt and stays off the Groceries list

### Requirement: Undo result toast
After an undo, a toast SHALL read `Restored <restored> items; left <unchanged> unchanged. Other shoppers’ purchases and newer requests are retained.`, followed by ` Saved undo awaiting home processing.` when the retraction cannot be published yet. `<unchanged>` SHALL count the checkout's accepted groceries not restored by this undo, including any an earlier undo restored. It SHALL use the success style only when nothing was unchanged or pending.

#### Scenario: Undo while held
- **WHEN** the shopper undoes a purchase while the home cannot be updated
- **THEN** the notice toast ends with ` Saved undo awaiting home processing.` and the item is back in My cart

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
