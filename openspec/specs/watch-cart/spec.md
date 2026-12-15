# watch-cart Specification

## Purpose

Covers how the shopper changes the cart on the Watch: optimistic add, remove and quantity edits, failed saves, notices, checkout, Buy anyway and `Recently cleared`. The underlying cart and purchase rules are in `personal-cart` and `personal-checkout`.

## Requirements

### Requirement: Optimistic cart edits
Add, Remove and cart quantity changes SHALL show at once, before their save finishes. An add SHALL move the row to the cart. A remove SHALL move the row back to groceries when the need was outstanding, available at the selected store and the home accepted changes at the last read; otherwise the row SHALL disappear. A returned row SHALL NOT be addable until its removal is saved. The item card SHALL close as soon as Add or Remove is accepted.

#### Scenario: Add from the card
- **WHEN** the shopper taps `Add to cart`
- **THEN** the card closes and the item is in the cart with a clock until it is saved

#### Scenario: Remove while saves are queued
- **WHEN** the shopper removes three entries in quick succession
- **THEN** all three are back in groceries at once, each with a clock

### Requirement: Edits save one at a time in tap order
Cart edits SHALL be saved to the Watch store one at a time, in the order tapped, with no limit on the number queued. Saving SHALL NOT wait for a network, the iPhone or an iCloud sync. Repeating a tap whose effect is already pending or saved SHALL do nothing. Changing a quantity and then changing it back SHALL save both changes.

#### Scenario: Rapid adds
- **WHEN** the shopper adds three items while the first save is still running
- **THEN** all three are in the cart at once and each is saved exactly once

#### Scenario: Remove a row that is still being added
- **WHEN** the shopper removes an item before its add has been saved
- **THEN** both save in order and no problem is reported

#### Scenario: Relaunch after saving
- **WHEN** the app relaunches offline after the edits were saved
- **THEN** the cart, quantities and groceries match what was shown

### Requirement: Edits never override another device
A queued edit SHALL apply only to the cart entry the shopper saw, or to the result of this Watch's own earlier edit to it. When another device has changed the entry, the edit SHALL fail with `This cart entry changed. Review it and try again.` or later queued edits to that item SHALL be dropped.

#### Scenario: iPhone changed the entry first
- **WHEN** the iPhone changed an entry's quantity and the Watch removes it from a row shown before that change was read
- **THEN** the removal is rejected and the entry stays

#### Scenario: Queued edit loses its base
- **WHEN** an add finds the entry already added by the iPhone and a quantity change is queued behind it
- **THEN** the quantity change is not saved and the Watch says `Later changes to this item were not applied. Check your cart before trying again.`

### Requirement: Queued edits keep their scope
A queued edit SHALL be saved only in the account, home access and store where it was tapped.

#### Scenario: Scope changed before saving
- **WHEN** a queued edit reaches the front of the queue after the selected store has changed
- **THEN** it is not saved and the Watch says `The shopping scope changed. Review the cart again.`

### Requirement: Failed saves are checked once, never retried
When a save fails, the Watch SHALL read its store once to learn whether the change was written, and SHALL NOT submit it again. If the change is there, no error SHALL be shown. If it is not, the Watch SHALL show the save's error under `Couldn’t update Shopping`, followed by ` Later changes to this item were not applied. Check your cart before trying again.` when later queued edits to the same item were dropped.

#### Scenario: Failed add
- **WHEN** an add fails and the read shows no cart entry
- **THEN** the item is back in groceries and an alert states the error

#### Scenario: Failed add keeps the quantity draft
- **WHEN** an add with quantity 4 fails and the shopper reopens the card
- **THEN** `Quantity to buy` shows 4

#### Scenario: Save that did commit
- **WHEN** a save reports an error but the read shows the change
- **THEN** the change stays and no alert remains

#### Scenario: Failed add with a dropped edit
- **WHEN** an add fails, the read shows no entry, and a quantity change was queued behind it
- **THEN** the alert is titled `Couldn’t update Shopping` and reads the add's error followed by `Later changes to this item were not applied. Check your cart before trying again.`

### Requirement: Queued edits after a failed save
Later queued edits to the same item SHALL be dropped; edits to other items SHALL continue.

#### Scenario: Queued edits after a failed save
- **WHEN** a save of `Milk` fails while a `Bread` edit is queued
- **THEN** the `Bread` edit continues

### Requirement: Unconfirmed edits
When the read after a failed save also fails, the edit SHALL stay shown as unconfirmed and the item's Add, Remove and quantity controls SHALL be disabled until any later read succeeds. The Watch SHALL say `Your cart update could not be confirmed. It may already be saved. Check the cart before trying again.`, followed by ` Later changes to this item were not applied. Check your cart before trying again.` when queued edits were dropped, and offer `Check cart`, which reads again.

#### Scenario: Check cart resolves it
- **WHEN** the shopper taps `Check cart` and the read succeeds
- **THEN** the row shows the saved state, its controls return, and the change is not submitted again

#### Scenario: Checkout while unconfirmed
- **WHEN** an edit is unconfirmed
- **THEN** `Check out` and the store buttons are disabled

#### Scenario: Preview or history while unconfirmed
- **WHEN** the checkout preview or a non-empty `Recently cleared` is open with an unconfirmed edit
- **THEN** it reads `A cart update could not be confirmed.` with `Check cart` (identifier `watch.cartEdits.check`)

### Requirement: Unconfirmed removes
An unconfirmed Remove SHALL instead show as a grocery row marked unconfirmed (clock, `Cart update not yet confirmed`) with its controls disabled. When the grocery would not return to the list, the row SHALL stay in the cart, marked the same way with its controls disabled, until a read resolves it.

#### Scenario: Unconfirmed removes
- **WHEN** a Remove fails and the check read also fails
- **THEN** the grocery row shows the clock and `Cart update not yet confirmed`, with its controls disabled

#### Scenario: Unconfirmed remove with no list to return to
- **WHEN** a Remove of a cart row that would not return to the list fails and the check read also fails
- **THEN** the row stays in the cart with the clock and `Cart update not yet confirmed`, with its controls disabled, until a read shows whether it is still in the cart

### Requirement: Actions wait for cart saves
Checkout, its confirmation, Buy anyway, Restore and store switching SHALL be disabled while any cart edit is saving or unconfirmed, or while another of these actions is running. Add and Remove from the card and swipe SHALL be disabled while one of these actions is running.

#### Scenario: Preview open during a save
- **WHEN** the checkout preview or `Recently cleared` is open while edits are saving
- **THEN** it shows a spinner with `Cart updates still finishing…` (identifier `watch.cartEdits.saving`) and its action is disabled

#### Scenario: VoiceOver action during checkout
- **WHEN** the shopper uses a row's VoiceOver Add action while a checkout is running
- **THEN** nothing is added and the Watch says `Another cart action is still finishing. Try again when it completes.`

### Requirement: Refusal messages for waiting actions
If one of these actions is still requested while edits are saving, the Watch SHALL say `Your cart updates are still finishing. Try again when they complete.` under `Still finishing`; while an edit is unconfirmed, `A cart update could not be confirmed. Check the cart before trying this action.` under `Check your cart`. This requirement is the one rule for store switching too; watch-app refers to it.

#### Scenario: Refusal messages for waiting actions
- **WHEN** a checkout request reaches the session while an edit is unconfirmed
- **THEN** the alert `Check your cart` says `A cart update could not be confirmed. Check the cart before trying this action.`

### Requirement: Notices
The Watch SHALL report problems and outcomes in an alert with `OK`, adding `Check cart` when an edit is unconfirmed. The title SHALL be `Still finishing` (refused because something is running), `Check your cart` (unconfirmed or dropped edits) or `Couldn’t update Shopping` (failure).

#### Scenario: Unconfirmed edit alert
- **WHEN** an edit is unconfirmed
- **THEN** the alert is titled `Check your cart` and offers `Check cart` and `OK`

### Requirement: Notice lifetime
A failure SHALL stay until the shopper dismisses it, starts a new command, or the account or home access changes. The other kinds SHALL also clear when the store changes or the home stops being readable. A failed background read SHALL NOT replace a failure or a `Check your cart` notice.

#### Scenario: Failure survives a refresh
- **WHEN** a cart save has failed and a periodic read succeeds
- **THEN** the `Couldn’t update Shopping` alert remains

#### Scenario: Store changes
- **WHEN** a `Still finishing` notice is up and the selected store changes
- **THEN** the notice clears

### Requirement: Checkout availability
`Check out` (identifier `watch.checkout.open`) SHALL appear on the groceries and `In cart` screens and SHALL be enabled only with a selected store, at least one cart entry that has no purchase notice and no unavailable reason, no edit saving or unconfirmed, and no other action running.

#### Scenario: Only an already-purchased entry
- **WHEN** the only cart entry has a purchase notice
- **THEN** `Check out` is disabled

### Requirement: Checkout preview
Tapping `Check out` SHALL capture the entries that are ready for checkout and open a preview sheet titled `Check out` showing `Check out 1 item?` or `Check out N items?`, `Your cart · <store>`, each captured name and quantity, `Only these captured items will be cleared. Changed items stay in your cart.`, `Clear 1 item` or `Clear N items` (identifier `watch.checkout.confirm`) and `Cancel`, which is disabled while the checkout runs.

#### Scenario: Entry changed before capture
- **WHEN** a ready entry changed on another device after the Watch last read it
- **THEN** no preview opens and the Watch says `This cart entry changed. Review it and try again.`

#### Scenario: Access lost before capture
- **WHEN** the home stopped accepting this shopper's changes after the last read
- **THEN** the Watch says `Household changes are unavailable. Your personal cart is retained.`

#### Scenario: Cancel
- **WHEN** the shopper taps `Cancel`
- **THEN** nothing changes

#### Scenario: Entry no longer available
- **WHEN** a ready entry has neither a live request nor a purchase notice when `Check out` is tapped
- **THEN** no preview opens and the Watch says `This item is no longer available. Your saved cart is retained.`

#### Scenario: Store not active
- **WHEN** the selected store was archived or deleted after the last read
- **THEN** no preview opens and the Watch says `The shopping scope changed. Review the cart again.`

### Requirement: Failed captures
When the capture cannot be made, no preview SHALL open and the reason SHALL be shown as a failure.

#### Scenario: Failed captures
- **WHEN** the capture throws
- **THEN** no preview opens and the reason shows under `Couldn’t update Shopping`

### Requirement: Checkout result
Confirming SHALL check out only the captured entries, without waiting for a network or the iPhone, and show a sheet titled `Result` with `Done`, reading `Checkout saved` with `N purchased.`, adding ` Household update will sync later.` when this device cannot publish the purchase yet. Captured entries that changed SHALL stay and be listed under `Left unchanged`. Purchased rows SHALL leave the cart at once.

#### Scenario: Partial checkout
- **WHEN** three items were captured and the iPhone changed one before confirmation
- **THEN** the result reads `2 purchased.` and lists the third under `Left unchanged`

#### Scenario: Every item changed
- **WHEN** all captured entries changed before confirmation
- **THEN** the result reads `Checkout saved` and `0 purchased.` and lists them under `Left unchanged`, and `Recently cleared` gains no entry

### Requirement: Failed checkout keeps its capture
A failed checkout SHALL keep the preview, and retrying SHALL use the same capture. The preview SHALL NOT be dismissible while the checkout is running.

#### Scenario: Retry after failure
- **WHEN** a checkout fails and the shopper taps `Clear 2 items` again
- **THEN** the same two captured entries are submitted and cannot be purchased twice

### Requirement: Buy anyway
A cart entry with an Already purchased notice SHALL show `Already purchased.` and SHALL be left out of ordinary checkout. When the home accepts changes and the entry is available at the selected store, its card SHALL offer `Buy anyway` (identifier `watch.item.buyAnyway`), which SHALL check out that one entry and acknowledge only the purchases known when the row was read. No preview or result screen SHALL be shown; the row leaves the cart and joins `Recently cleared`.

#### Scenario: Buy anyway
- **WHEN** the shopper taps `Buy anyway`
- **THEN** that entry alone is purchased, and the card closes back to the list

#### Scenario: Second purchase arrives
- **WHEN** another purchase of the item syncs after the row was read and the shopper taps `Buy anyway`
- **THEN** nothing is purchased, the Watch says `This item was already purchased. Choose Buy anyway to continue.` and rereads, so a second tap acknowledges the new purchase

#### Scenario: Own purchase on another device
- **WHEN** the shopper bought `Milk` on their iPhone while an older `Milk` entry is in their cart on the Watch
- **THEN** the Watch row shows `Already purchased.`, not a purchase by another shopper

### Requirement: Recently cleared
`Recently cleared`, reached from `Stores`, SHALL list this shopper's checkouts in the current home, newest first, headed by the store name or `Saved purchase`, with `N purchased` (adding ` · Sync pending` until published) or `Purchase restored` when every item was restored. One never to be sent SHALL instead add ` · Not sent: ` (` · Undo not sent: ` for an undo) and its reason. With none it SHALL read `Nothing to recover`. It SHALL survive relaunch.

#### Scenario: Just checked out
- **WHEN** the shopper opens `Recently cleared` right after a checkout of two items
- **THEN** the first entry reads `2 purchased · Sync pending`

#### Scenario: Left the home
- **WHEN** the shopper checked out two items offline and then left the home
- **THEN** the entry reads `2 purchased · Not sent: you left this Home`

#### Scenario: Reasons a checkout is not sent
- **WHEN** a checkout will never be sent
- **THEN** its reason reads `Home deleted`, `saved without access`, `you left this Home` or `access lost`, matching My purchases on iPhone

### Requirement: Restore cleared items
`Restore items` SHALL be enabled when the home accepts changes, the checkout purchased something that is not all restored, and no edit or action is in flight. It SHALL confirm with `Restore your cleared items?` and `Newer changes will be kept. Other shoppers’ carts are unchanged.`, offering `Restore items` and `Cancel`, then show `Restore saved` with `N restored; M skipped.` (adding ` Household update will sync later.` when it cannot be published yet) and skipped names under `Left unchanged`.

#### Scenario: Changed since checkout
- **WHEN** the shopper restores a checkout of two items, one of which was added to the cart again since
- **THEN** one entry returns and the result reads `1 restored; 1 skipped.`

#### Scenario: Offline restore
- **WHEN** the shopper restores with no network
- **THEN** restored entries available at the selected store are back in the cart at once

#### Scenario: Read-only home
- **WHEN** the home is read-only
- **THEN** the history is listed and `Restore items` is disabled

#### Scenario: Already restored elsewhere
- **WHEN** the checkout is restored on iPhone while the Watch's `Restore your cleared items?` confirmation is open, and the shopper then taps `Restore items`
- **THEN** nothing is restored and the alert reads `This purchase was already restored.`

### Requirement: Restore follows the iPhone rules
Which items return SHALL follow purchase-history's Undo only restores matching groceries.

#### Scenario: Restore follows the iPhone rules
- **WHEN** an item was added to the cart again since checkout
- **THEN** it is skipped by Restore as by `Undo this purchase` on iPhone

### Requirement: Buy anyway that purchases nothing
When Buy anyway purchases nothing, the Watch SHALL say the item was already purchased only when the entry has a purchase the row did not acknowledge, and otherwise SHALL say the entry changed. Either way it SHALL reread its store, so the next tap uses a fresh row.

#### Scenario: Entry changed before Buy anyway
- **WHEN** the entry, its purchase rules or the need changed after the row was read and the shopper taps `Buy anyway`
- **THEN** nothing is purchased, the Watch says `This cart entry changed. Review it and try again.` and rereads
