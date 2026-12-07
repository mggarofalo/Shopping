# personal-checkout Specification

## Purpose

Covers checking out a personal cart: capture and confirm, how a receipt fulfils shared demand, undo, purchase history, and the outbox that publishes receipts to the household after the private save.

## Requirements

### Requirement: Prepare a checkout capture
`Check out (N)` SHALL capture the visible cart entries for the selected store without writing anything. Each capture SHALL record the entry, the notices shown, the household demand evidence, the purchase rules and the grocery revision. If the store selection changes while preparing, the capture SHALL be dropped.

#### Scenario: Capture
- **WHEN** My cart shows 3 entries at Costco and the user taps `Check out (3)`
- **THEN** the Check out sheet lists those 3 entries and nothing is written yet

### Requirement: Preparation is all-or-nothing
Preparation SHALL fail as a whole if any entry's token is stale, any entry is not eligible at the selected store, any entry has neither a live request nor a purchase notice, or the store is missing or archived.

#### Scenario: Stale entry
- **WHEN** another device changed an entry's quantity just before the user taps `Check out (3)`
- **THEN** preparation fails and the alert `Couldn’t update cart` appears

### Requirement: Check out sheet
The `Check out` sheet SHALL show `<n> items · <store name or All stores>`, each captured row, and `Only these captured items will be checked out. Changed items are kept for review.` Each purchase notice SHALL need an explicit `Already purchased. Buy anyway` toggle before `Confirm` is enabled.

#### Scenario: Notice must be acknowledged
- **WHEN** a captured entry has an Already purchased notice
- **THEN** Confirm stays disabled until its Buy anyway toggle is on

### Requirement: Confirm checks each capture
On confirm, a capture SHALL be accepted only when its entry token, store eligibility, grocery revision, purchase rules (ignoring revision counters) and demand evidence are unchanged and every current notice was acknowledged. Any other capture SHALL be skipped, not failed. The private checkout intent SHALL be saved even when nothing is accepted.

#### Scenario: Request changed after capture
- **WHEN** the household changes `Eggs` from quantity 2 to 3 between Check out and Confirm
- **THEN** `Eggs` is skipped and stays in the cart, and the toast reads `Checked out 2 items. Kept 1 changed items.`

#### Scenario: Unrelated edits
- **WHEN** an unrelated store is renamed between Check out and Confirm
- **THEN** every capture is accepted

#### Scenario: Household not yet updated
- **WHEN** the checkout cannot be published to the home yet
- **THEN** the toast ends with ` Household sync pending.`

### Requirement: Checkout takes effect locally at once
After a confirmed checkout, the purchased entries SHALL leave My cart and the purchased groceries SHALL leave my Groceries list immediately, before the household receipt is published.

#### Scenario: Offline checkout
- **WHEN** the shopper checks out offline and relaunches the app
- **THEN** the purchased items are still gone from the cart and Groceries

### Requirement: Fulfilment follows the captured evidence
A purchase receipt SHALL fulfil a grocery only while the grocery's demand evidence and purchase rules still equal those captured. A demand edit or rule change that arrives later, in either delivery order, SHALL make the grocery outstanding again.

#### Scenario: Late rule change
- **WHEN** a purchase-rule change made before checkout arrives after the receipt
- **THEN** the grocery returns to the list

#### Scenario: Request re-added
- **WHEN** `Granola` was checked out and someone adds `Granola` again
- **THEN** a new `Granola` grocery appears on the list, inheriting neither the old receipt nor the old cart entry

### Requirement: Checkout hides only matching entries
A checkout SHALL hide the cart entry only while the captured generation and edit evidence still match. An unseen quantity edit or remove-and-add SHALL bring the entry back with an `Already purchased` notice from the shopper's own receipt.

#### Scenario: Unseen Watch edit
- **WHEN** the Watch changed an entry's quantity offline before the iPhone checkout synced
- **THEN** the entry reappears with the Watch quantity and an `Already purchased` notice

### Requirement: Undo a purchase
`Undo this purchase` SHALL restore only the shopper's own checkout. A grocery SHALL be restored only when no replacement occurrence supersedes it, it was not restored already, and its cart edits and demand evidence still equal those captured. A restored entry SHALL return to the cart and stop counting as fulfilled by that checkout; other shoppers' receipts SHALL still apply. A restore record SHALL be saved even when nothing is restored.

#### Scenario: Undo after replacement
- **WHEN** the user checks out `Milk` and `Bread`, `Milk` is added again, and the user undoes the purchase
- **THEN** only `Bread` is restored and the toast reads `Restored 1 items; left 1 unchanged. Other shoppers’ purchases and newer requests are retained.`

#### Scenario: Shared retraction
- **WHEN** a household retraction arrives for a purchase
- **THEN** it never puts anything back into a private cart

### Requirement: Purchase history
With personal carts set up, `Recently cleared` on Groceries SHALL open `My purchases`, listing each checkout newest first under its date, with accepted item titles. A restored item SHALL be marked `Undone`, and a fully restored checkout SHALL show `Purchase undone` instead of `Undo this purchase`. The screen SHALL show `No purchases yet` when empty.

#### Scenario: Pending publication
- **WHEN** a checkout was made offline
- **THEN** its history section shows `Saved purchase awaiting home processing`

### Requirement: Publication to the household
Checkout and undo SHALL save their private intent first and return; a background outbox SHALL then write the household purchase receipt or retraction and a private completion marker. Receipt IDs SHALL be derived from the checkout and grocery, so a repeated pass never writes a receipt twice. The outbox SHALL run once after each command and retry at launch, on foreground and after access recovery.

#### Scenario: Crash after intent
- **WHEN** the app is killed after saving a checkout intent but before publishing
- **THEN** the next launch publishes the receipt exactly once

### Requirement: Publication failures are isolated
Each checkout, undo and presence update SHALL be retried independently, so one failure never blocks the others. Access-related failures SHALL leave the effect held. An existing household record with the same ID and a different payload SHALL fail as corrupt. History SHALL report each checkout as `published`, `pending` or `held`.

#### Scenario: One corrupt checkout
- **WHEN** one pending checkout is corrupt and two others are valid
- **THEN** the two valid receipts are published and the failure is reported

### Requirement: Effects from an earlier membership are not sent
Checkout, undo and presence effects captured under an earlier home membership SHALL be retained privately and SHALL never be published after the shopper leaves or rejoins that home.

#### Scenario: Rejoin
- **WHEN** a shopper checks out offline, leaves the home, then rejoins it
- **THEN** the earlier checkout stays in their history and its receipt is never published
