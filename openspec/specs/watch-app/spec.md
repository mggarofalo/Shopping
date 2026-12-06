# watch-app Specification

## Purpose

Covers the watchOS companion, which runs its own account store: home and store choice, the groceries and cart lists, optimistic cart edits, checkout and Buy anyway, recovery, notices, sync status, account changes and invitation acceptance.

## Requirements

### Requirement: Watch runs its own account replica
The Watch app SHALL open its own per-account store for the signed-in iCloud account and work without the paired iPhone. It SHALL show `Loading groceries` while loading, `Set up Shopping` with a message when no household has synced or the store cannot open, and `Groceries unavailable` with a message otherwise; both non-ready screens SHALL offer `Try again`. A normal launch SHALL never show demo groceries.

#### Scenario: Not yet synced
- **WHEN** a new Watch has no household data yet
- **THEN** it shows `Set up Shopping` with `Waiting for your household to sync from iCloud. Accept a household invitation or finish setup on your iPhone.` and `Try again`

### Requirement: One home and one store at a time
The Watch SHALL show one home: the saved selection for the same account, otherwise the first household by UUID, labelled with the same distinct home name as the iPhone, or `Saved Home` when unnamed. It SHALL list active stores in Settings order. With no valid selected store it SHALL show the `Stores` chooser and SHALL NOT fall back to all stores. The selection SHALL be saved per account and rewritten only when it changes.

#### Scenario: Archived saved store
- **WHEN** the saved store is archived on the iPhone
- **THEN** the Watch shows the store chooser instead of a list

### Requirement: Watch store counts
Each store in the Watch chooser SHALL show `Only buy here` and `Can buy here` counts over every outstanding grocery not in my cart, whatever store is selected. Another shopper's cart SHALL NOT reduce them.

#### Scenario: Counts stable across stores
- **WHEN** the shopper switches from Costco to Publix
- **THEN** each store's counts are unchanged

### Requirement: Groceries and cart lists
The Watch groceries list SHALL show outstanding groceries available at the selected store that are not in my cart, only while the home allows changes. The cart SHALL show my entries that are eligible at the store, plus entries whose rules are unresolved or restricted only to inactive stores, so they can be removed. Both SHALL group by category (active in Settings order, then archived, then `Uncategorized`) and sort by name then UUID.

#### Scenario: Unavailable here
- **WHEN** Publix is selected on the Watch and `Paper towels` may only be bought at Costco
- **THEN** `Paper towels` is not in the Watch groceries list

#### Scenario: Empty lists
- **WHEN** nothing is left at the store and the cart is empty
- **THEN** the lists read `Nothing to get here` and `Your cart is empty`

### Requirement: Watch rows
Watch rows SHALL show the name and, where they apply, urgency, other shoppers' presence, quantity, a pending-save mark and the `Only buy here` / `Can buy here` symbol.

#### Scenario: Pending save
- **WHEN** a cart edit for a row is still saving
- **THEN** the row shows the pending mark and VoiceOver reads `Saving your cart`

### Requirement: Item card
Tapping a row SHALL open an `Item` card with the name, rule, `Urgent`, `One-time item`, notes, a quantity control (`Your cart quantity` for cart rows, `Quantity to buy` otherwise), other shoppers' presence with `Presence may be out of date.`, and `Add to cart` or `Remove from your cart`. Quantity SHALL be unspecified (`—`) or 1 to 99.

#### Scenario: Read-only home
- **WHEN** the shopper's access to the home is read-only
- **THEN** the card offers Remove for a cart entry and says `Household changes are unavailable. You can still remove your saved cart items.`

#### Scenario: No eligible store
- **WHEN** a cart entry may only be bought at stores that are now archived
- **THEN** the card says `No eligible store is available. You can remove this saved entry.`

### Requirement: Optimistic serial cart edits
Add, Remove and quantity changes on the Watch SHALL be shown at once and saved to the Watch store one at a time, in tap order, with no limit on queue length. The card SHALL close when Add or Remove is accepted. Repeating an identical pending command SHALL do nothing. A removed row SHALL return to groceries immediately and stay save-pending until its save completes.

#### Scenario: Rapid adds
- **WHEN** the shopper swipes Add on three items while the first save is still running
- **THEN** all three move to the cart at once and each is saved exactly once

### Requirement: Failed Watch saves are checked, not retried
A failed save SHALL be checked against one fresh read and never retried automatically. A failed Add SHALL keep its quantity as a draft. If the read cannot confirm the save, further edits to that item SHALL be blocked until it is confirmed.

#### Scenario: Unconfirmed save
- **WHEN** a save fails and the fresh read cannot show whether it applied
- **THEN** the Watch says `Your cart update could not be confirmed. It may already be saved. Check the cart before trying again.`

### Requirement: Reads never block edits
A Watch read that overlaps a local save SHALL be discarded and repeated. Reads SHALL be coalesced: a reload SHALL run 200 ms after it is requested, the Watch SHALL refresh when it becomes active and every 60 seconds while active, and after imports that changed data. Sync activity alone SHALL update only the sync icon.

#### Scenario: Import during save
- **WHEN** an iPhone change imports while a Watch add is saving
- **THEN** the add is kept and the imported change appears on the next read

### Requirement: Watch notices
The Watch SHALL report problems in alerts titled `Cart changed`, `Still finishing`, `Check your cart` or `Couldn’t update Shopping`, with `OK` and, when an edit is unconfirmed, `Check cart`. A failure SHALL stay until acknowledged, a new command is accepted, or the account or home authority changes; other notices SHALL also clear when the store changes.

#### Scenario: Failure survives refresh
- **WHEN** a cart save fails and a periodic refresh runs
- **THEN** the `Couldn’t update Shopping` alert remains

### Requirement: Watch checkout availability
`Check out` SHALL be enabled only with a selected store, at least one cart entry ready for checkout (no purchase notice and no unavailable reason), and no edits saving or unconfirmed.

#### Scenario: Checkout while saving
- **WHEN** a quantity change is still saving and the shopper taps Check out
- **THEN** the Watch says `Your cart updates are still finishing. Try again when they complete.`

#### Scenario: Unconfirmed edit
- **WHEN** an edit could not be confirmed and the shopper taps Check out
- **THEN** the Watch says `A cart update could not be confirmed. Check the cart before trying this action.`

### Requirement: Watch checkout preview and result
The preview SHALL show `Check out 1 item?` or `Check out N items?`, `Your cart · <store>`, the captured rows and `Only these captured items will be cleared. Changed items stay in your cart.`, with `Clear 1 item` or `Clear N items` and `Cancel`. Only captured rows SHALL be checked out. A failed checkout SHALL keep the preview for a retry with the same capture.

#### Scenario: Result
- **WHEN** two of three captured items are purchased and the household update is pending
- **THEN** the result reads `Checkout saved` and `2 purchased. Household update will sync later.`, listing the third under `Left unchanged`

#### Scenario: Empty capture
- **WHEN** no cart entry is ready at capture time
- **THEN** the Watch says `Your cart changed. There are no eligible items to check out.`

### Requirement: Buy anyway on the Watch
A cart row with a purchase notice SHALL be excluded from checkout until the shopper taps `Buy anyway`, which SHALL check out that single entry and acknowledge only the receipts that were displayed. A newer purchase that arrives after the notice was shown SHALL NOT be acknowledged implicitly.

#### Scenario: Second purchase arrives
- **WHEN** another shopper's second receipt arrives after the notice was shown and the shopper taps Buy anyway
- **THEN** the checkout fails with `This item was already purchased. Choose Buy anyway to continue.`

### Requirement: Recently cleared on the Watch
`Recently cleared` SHALL list my checkouts by store name (`Saved purchase` when unknown) with `<n> purchased` or `Purchase restored`, adding ` · Sync pending` when not yet published, or `Nothing to recover`. `Restore items` SHALL confirm with `Restore your cleared items?` and `Newer changes will be kept. Other shoppers’ carts are unchanged.`

#### Scenario: Restore
- **WHEN** the shopper restores a checkout of two items, one of which was re-added since
- **THEN** one entry returns to the cart and the result reads `Restore saved` with `1 restored; 1 skipped.`

### Requirement: Sync status icon
The Watch SHALL show a sync icon that reads `Sync needs attention` when a cloud failure or attention message exists, `iCloud working` while syncing, `Recent activity completed` after an upload or download, and `Waiting for iCloud` otherwise. Tapping it SHALL open `Sync` details listing the current messages. The Watch SHALL NOT show routine sync banners.

#### Scenario: Cached account
- **WHEN** the Watch launches offline with a saved account
- **THEN** the sync details include `Using saved account. Changes sync when iCloud confirms it.`

### Requirement: Account change on the Watch
When the iCloud account changes, the Watch SHALL discard queued edits, clear the screen, sheets and notices, reload under the new account, and retire the old account's store without exposing its cart.

#### Scenario: Queued add after switch
- **WHEN** an add is queued and the account changes before it saves
- **THEN** the add is never saved under either account

#### Scenario: Old store cannot close
- **WHEN** the previous account's store cannot be closed
- **THEN** the Watch says `The previous account store could not be closed. Relaunch Shopping to retry.`

### Requirement: Invitation acceptance on the Watch
The Watch SHALL accept a household share forwarded to it only for the same account, a matching container, a private-user role with read-write or read-only permission, and the account's shared store.

#### Scenario: Accepted
- **WHEN** a valid share for the Watch's account arrives
- **THEN** the sync details say `Invitation accepted. Waiting for your household to arrive.`

#### Scenario: Invitation for another account
- **WHEN** a share for a different iCloud account reaches the Watch
- **THEN** it is not accepted
