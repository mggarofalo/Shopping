# watch-app Specification

## Purpose

Covers what the watchOS companion shows: its screens, the one home and store it works in, the groceries and cart lists, rows, the item card and their accessibility. Cart edits, checkout and recovery are in `watch-cart`. The account store, refresh, sync status and invitations are in `watch-sync`.

## Requirements

### Requirement: Independent Watch app
The Watch app (display name `Milk & Bananas`, watchOS 10 or later) SHALL run without the paired iPhone, reading and writing its own on-device store for the signed-in iCloud account. A normal launch SHALL NOT show demo groceries.

#### Scenario: iPhone left behind
- **WHEN** a Watch that has already synced its household launches with the iPhone off
- **THEN** it shows the saved home, stores, groceries and cart from its own store

### Requirement: Loading and setup screens
The Watch SHALL show `Loading groceries` until its first read finishes. If that read fails, it SHALL show `Groceries unavailable`, the error and `Try again`. When it has no usable account store or no home to show, it SHALL show `Set up Shopping`, a message and `Try again`.

#### Scenario: Household not synced yet
- **WHEN** the account store opens and holds no home and no saved cart
- **THEN** the screen shows `Set up Shopping` with `Waiting for your household to sync from iCloud. Accept a household invitation or finish setup on your iPhone.` and `Try again`

#### Scenario: iCloud download failing before any home arrives
- **WHEN** no home has arrived and iCloud reports a failed operation
- **THEN** the message is the iCloud failure sentence, for example `iCloud download failed. iCloud storage is full. Free some iCloud space to resume syncing.`

#### Scenario: Signed out
- **WHEN** the Watch has no iCloud account
- **THEN** the message is `Sign in to iCloud to set up your personal cart.`

#### Scenario: Account temporarily unavailable with nothing saved
- **WHEN** iCloud cannot say which account is signed in and the Watch has no saved account
- **THEN** the message is `Your iCloud account is temporarily unavailable. Try again later.`

#### Scenario: Restricted account
- **WHEN** iCloud reports the account as restricted
- **THEN** the message is `This device cannot access the iCloud account.`

#### Scenario: Invitation outcome before any home arrives
- **WHEN** no home has arrived and an invitation was accepted or refused
- **THEN** the message is the sync details message, for example `Invitation accepted. Waiting for your household to arrive.`, followed by the iCloud failure sentence if there is one

#### Scenario: Previous account store still open
- **WHEN** the account changed and the previous account's store could not be closed
- **THEN** the message is `The previous account store could not be closed. Relaunch Shopping to retry.`

#### Scenario: Store cannot open
- **WHEN** the saved store cannot be opened for a reason that has no account message
- **THEN** the message is `Saved shopping data could not be opened. Relaunch Shopping to retry; your data is retained.`

#### Scenario: Account changed during setup
- **WHEN** the account check reports a different account from the saved binding
- **THEN** the message is `Your iCloud account changed. Reconnect before opening a personal cart.`

#### Scenario: First read fails
- **WHEN** the first read after launch throws
- **THEN** the screen shows `Groceries unavailable`, the error and `Try again`, and no alert

### Requirement: Failed reads keep the screen
A failed reread after groceries were shown SHALL leave the screen in place and show the alert `Couldn’t update Shopping` from watch-cart.

#### Scenario: Failed reads keep the screen
- **WHEN** a reread fails after groceries were shown
- **THEN** the groceries stay and the alert `Couldn’t update Shopping` shows the error

### Requirement: Setup messages from account errors
When the account or store cannot be resolved, the message SHALL be the account error's sentence from `shopper-account` or a personal-cart error's sentence, and otherwise the fallback below. This screen SHALL NOT offer the sync status button.

#### Scenario: Setup messages from account errors
- **WHEN** the account cannot be identified
- **THEN** `Set up Shopping` shows `The iCloud account could not be identified.`

### Requirement: One home at a time
The Watch SHALL show one home and SHALL offer no way to change it. It SHALL consider only homes the iPhone's home discovery offers: complete, not deleted, not left or lost. On first use it SHALL take the one with the lowest UUID and save that choice per account. It SHALL keep the saved home while it remains such a home, and otherwise move to the lowest-UUID one. With none, it SHALL show a retained cart or checkout history, the saved home's first, as `Saved Home`.

#### Scenario: Another home arrives
- **WHEN** the Watch has saved a home and a second home with a lower UUID then syncs
- **THEN** the Watch keeps showing the saved home

#### Scenario: Saved home deleted or left
- **WHEN** the saved home is deleted or left and another home is on the Watch
- **THEN** the Watch shows the other home and saves it as its choice

#### Scenario: Saved home read-only
- **WHEN** the shopper's access to the saved home becomes read-only
- **THEN** the Watch keeps showing that home

#### Scenario: Saved home gone, cart or purchases retained
- **WHEN** the saved home's records are no longer usable on the Watch, no other home is, and its private cart or checkout history remains
- **THEN** the Watch shows `Saved Home`, `No stores available`, `Your cart` if the cart has entries, and `Recently cleared`, with Restore disabled

#### Scenario: Saved home gone, nothing retained
- **WHEN** the saved home's records are no longer usable, no other home is, and no cart or checkout history exists
- **THEN** the Watch shows `Set up Shopping` with the waiting message

### Requirement: Home label
The Groceries, `Stores` and `In cart` screens SHALL name the home, using the same distinct home name as the iPhone (a role such as `Owner`, `Member` or `Read-only`, or a generated tag, is added only when names collide), or `Saved Home` when the home record is missing. The label's identifiers SHALL be `watch.home.groceries`, `watch.home.stores` and `watch.home.cart`, and VoiceOver SHALL read `Home, <name>`.

#### Scenario: Renamed home
- **WHEN** the iPhone renames the home and the change syncs
- **THEN** the Watch shows the new name after its next read

### Requirement: Store selection
The Watch SHALL list the home's active stores in Settings order in a `Stores` screen. With no valid selected store it SHALL show `Stores` as its main screen and SHALL NOT show an all-stores list. The selected store SHALL be saved per account, SHALL survive relaunch, and the saved file SHALL be rewritten only when the choice changes. Saving it SHALL be best effort: a failed write SHALL NOT fail the read, and the next read SHALL try again.

#### Scenario: Choosing a store
- **WHEN** the shopper taps a store in `Stores`
- **THEN** the Watch shows that store's groceries and closes the chooser

#### Scenario: Selected store archived
- **WHEN** the selected store is archived on another device
- **THEN** the Watch shows `Stores` instead of a list

#### Scenario: No active stores
- **WHEN** the home has no active store
- **THEN** `Stores` reads `No stores available`

#### Scenario: Cart without a store
- **WHEN** no store is selected and the cart has entries
- **THEN** `Stores` offers `Your cart`, which lists every cart entry, and `Recently cleared`

#### Scenario: Cart links with a store selected
- **WHEN** a store is selected and `In cart` would list at least one entry for it
- **THEN** `Stores` offers `Your cart`; `Recently cleared` is offered whether or not the cart is empty

#### Scenario: Saved choice cannot be written
- **WHEN** the selected-store file cannot be written
- **THEN** the read still shows the groceries, and a later read writes the choice once the file can be written

### Requirement: Store switching waits for cart saves
Store buttons SHALL follow the rule in watch-cart `Actions wait for cart saves`.

#### Scenario: Switch during a save
- **WHEN** an add is still saving and the shopper opens `Stores`
- **THEN** the store buttons are disabled until the save finishes

### Requirement: Store counts
Each store in `Stores` SHALL show two counts, `Only buy here` (`lock.fill`) and `Can buy here` (`lock.open.fill`), the rows' symbols, as defined by store-eligibility's Store counts, whatever store is selected, counting only needs the groceries list may show. Another shopper's cart SHALL NOT reduce the counts. Each button SHALL have identifier `watch.store.<store UUID>` and read `N only buy here, M can buy here`, prefixed `Selected. ` for the selected store.

#### Scenario: Counts stable across stores
- **WHEN** the shopper switches from Costco to Publix with no cart change
- **THEN** each store's counts are unchanged

#### Scenario: Own cart reduces the count
- **WHEN** the shopper adds an Any store grocery to the cart
- **THEN** every store's `Can buy here` count drops by one

#### Scenario: Read-only home
- **WHEN** the shopper's access to the home becomes read-only
- **THEN** every store shows `0 only buy here, 0 can buy here`

### Requirement: Groceries screen
With a store selected, the list SHALL begin with the home label, followed by a row with the store name (identifier `watch.store.switch`, label `Change store, <name>`), which opens `Stores`, and the sync status button. Both rows SHALL scroll with the list. `View cart` (identifier `watch.cart.open`, label `View cart, 1 item` or `View cart, N items`) and `Check out` SHALL stay at the bottom of the screen.

#### Scenario: Scrolled list
- **WHEN** the shopper scrolls down a long list
- **THEN** the store row scrolls out of view and `View cart` and `Check out` stay on screen

### Requirement: Which groceries are listed
The groceries list SHALL show outstanding needs that are available at the selected store and not in the shopper's own cart, only while the home accepts this shopper's changes. A need whose records have not fully arrived SHALL be left out until they do.

#### Scenario: Restricted to another store
- **WHEN** Publix is selected and `Paper towels` may only be bought at Costco
- **THEN** `Paper towels` is not listed

#### Scenario: Read-only home
- **WHEN** the shopper's access to the home becomes read-only
- **THEN** the groceries list reads `Household changes are unavailable. Your personal cart and purchases are saved.`

#### Scenario: Nothing left
- **WHEN** nothing is left to get at the selected store
- **THEN** the list reads `Nothing to get here`

### Requirement: Cart screen
`View cart` SHALL open `In cart`, listing the shopper's cart entries that are available at the selected store, plus entries whose purchase rules are unresolved or name only archived or missing stores, so they can be removed. Entries restricted to a different active store SHALL be hidden and SHALL NOT be counted in `View cart`. An empty screen SHALL read `Your cart is empty`.

#### Scenario: Other store's entry
- **WHEN** a cart entry may only be bought at Costco and Publix is selected
- **THEN** it is not in `In cart` and is not counted

#### Scenario: Archived-only entry
- **WHEN** a cart entry may only be bought at a store that is now archived
- **THEN** it is listed at every selected store and can be removed

### Requirement: Category grouping
Both lists SHALL group by category: active categories in Settings order, then archived categories, then `Uncategorized`. Rows within a category SHALL sort by name, then need UUID.

#### Scenario: Optimistic row placement
- **WHEN** an add moves a row into the cart before its save finishes
- **THEN** the row appears in its category in the same order a later read gives

### Requirement: Row content
Each row SHALL show the name and, where they apply, an urgency mark, another-shopper mark, quantity, pending-save clock and the `Only buy here` (`lock.fill`) or `Can buy here` (`lock.open.fill`) symbol. `Only buy here` means the selected store is the only active store the need allows and the need is not Any store. The name SHALL truncate to one line at standard text sizes and wrap at accessibility sizes.

#### Scenario: Only one allowed store
- **WHEN** a need allows only the selected store
- **THEN** its row shows the closed padlock

#### Scenario: Pending save
- **WHEN** a cart edit for a row is still saving
- **THEN** the row shows the clock

### Requirement: Row accessibility
Each row SHALL have identifier `watch.item.<row id>`, the item name as its label, the hint `Opens item details`, and a value built in order from the parts that apply: `Quantity N`, `Only buy here` or `Can buy here`, `Urgent`, one of `Cart update not yet confirmed`, `Saving your cart` or `In your cart`, `Also in another shopper’s cart`, the purchase notice and the unavailable reason. Rows SHALL offer the VoiceOver action `Add to your cart` or `Remove from your cart` when that edit is allowed.

#### Scenario: Pending row read aloud
- **WHEN** VoiceOver focuses a row whose add is still saving
- **THEN** the value includes `Saving your cart`

### Requirement: Swipe actions
A full or partial trailing swipe SHALL offer `Add` on a grocery row that can be added, using the need's quantity, or `Remove` on a cart row.

#### Scenario: Swipe add
- **WHEN** the shopper swipes `Add` on a grocery with quantity 2
- **THEN** the cart entry has quantity 2

### Requirement: Item card
Tapping a row SHALL open `Item` with the name, the store rule, `Urgent`, `One-time item`, notes and the unavailable reason, where they apply.

#### Scenario: Row disappears while the card is open
- **WHEN** the need shown on the card leaves both lists
- **THEN** the card reads `This item has changed. Return to the list to see the latest groceries.`

### Requirement: Item card actions
A cart row's card SHALL offer `Remove from your cart` (identifier `watch.item.remove`). The card of a grocery row that can be added SHALL keep an `Add to cart` button at the bottom (identifier `watch.item.add`, label `Add to your cart`). While the row is saving, the bottom SHALL instead show its save state (identifier `watch.item.add.pending`).

#### Scenario: Saving
- **WHEN** the card's row has a save pending
- **THEN** the bottom reads `Saving cart…`

#### Scenario: Unconfirmed edit
- **WHEN** the card's add, quantity change or removal is unconfirmed
- **THEN** the bottom reads `Update unconfirmed`

### Requirement: Card quantity control
The card SHALL show a quantity control headed `Your cart quantity` for a cart row and `Quantity to buy` for a grocery row. The value SHALL be 1 to 99 or unspecified, shown as `—`. Increase from unspecified SHALL give 1. Decrease SHALL be disabled at 1 and when unspecified, Increase at 99.

#### Scenario: Draft starts from the need
- **WHEN** the card opens for a grocery with quantity 3
- **THEN** `Quantity to buy` shows 3, as a draft that only `Add to cart` saves

#### Scenario: Draft not saved
- **WHEN** the shopper raises `Quantity to buy` and leaves the card without adding
- **THEN** neither the need nor the cart changes

#### Scenario: Add with a cleared quantity
- **WHEN** the shopper taps `Clear quantity` and then `Add to cart` on a need with quantity 3
- **THEN** the cart entry has no quantity

### Requirement: Card quantity accessibility
`Clear quantity` SHALL appear only when a quantity is set and SHALL set it to unspecified. The buttons SHALL read `Decrease your quantity` and `Increase your quantity`, with the accessibility value N or `Not specified`; the value between them SHALL read N or `Quantity not specified` to VoiceOver.

#### Scenario: Card quantity accessibility
- **WHEN** VoiceOver focuses the quantity value with no quantity set
- **THEN** it reads `Quantity not specified`

### Requirement: Other shoppers on the card
When another shopper's cart holds the need, the card SHALL show `Other shoppers` with `Another shopper: N in cart` or `Another shopper has this in their cart` for each, and `Presence may be out of date.` These lines SHALL be read-only.

#### Scenario: Partner has it
- **WHEN** another shopper's synced presence shows two of this item
- **THEN** the card reads `Another shopper: 2 in cart` and the shopper can still add it

### Requirement: Unavailable cart entries
A cart row that cannot be bought SHALL state one reason, SHALL still allow Remove and quantity changes, and SHALL NOT be checked out. When several reasons apply, the first matching scenario below, in order, SHALL win.

#### Scenario: Home does not accept changes
- **WHEN** the shopper's access to the home is read-only
- **THEN** the card says `Household changes are unavailable. You can still remove your saved cart items.`

#### Scenario: Unresolved rules
- **WHEN** the entry's purchase rules are unresolved, whether or not one of its stores is active
- **THEN** the card says `Purchase rules are unavailable. Remove this saved entry or wait for synchronization.`

#### Scenario: No active store
- **WHEN** the entry's rules are resolved, it is not Any store, and none of its stores is active
- **THEN** the card says `No eligible store is available. You can remove this saved entry.`

#### Scenario: Household list unreadable
- **WHEN** the household list cannot be read, so whether the need is still listed is unknown
- **THEN** the card says `The household list could not be read. Your saved cart entry is retained.` and does not say the item is gone

#### Scenario: Need gone
- **WHEN** the need has left the household list and there is no purchase notice
- **THEN** the card says `This item is no longer on the household list.`
