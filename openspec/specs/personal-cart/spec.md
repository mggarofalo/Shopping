# personal-cart Specification

## Purpose

Covers each shopper's private cart across iPhone and Watch: cart commands and their conflict rules, how entries outlive their source, Already purchased notices, local-first commits, the My cart screen and the Cart item sheet. Account identity is in `shopper-account`, advisory presence in `cart-presence`, carts from other homes in `saved-carts`, checking out in `personal-checkout` (which owns the `Check out (N)` button, `Buy anyway` and their enablement), and the device-local cart and the review of its old entries in `legacy-cart`.

## Requirements

### Requirement: Private cart records are append-only
Private cart records SHALL have no relationships to the household graph and SHALL never be associated with a household share. A save SHALL be rejected if it updates or deletes a private cart record, inserts one outside the account's private store, or inserts one from a context not authorised for that record's binding. Legacy review records SHALL likewise only be saved in the private store.

#### Scenario: Unauthorised write
- **WHEN** a context without the account's authorisation inserts a private cart record
- **THEN** the save fails with `Household changes are unavailable. Your personal cart is retained.` and nothing is written

### Requirement: Commands are idempotent by operation
Every cart command SHALL carry an operation ID and SHALL be saved with it. Repeating the same command with the same operation ID, including after relaunch, SHALL return the saved result and write nothing more. Reusing an operation ID for a different command SHALL fail.

#### Scenario: Retry after relaunch
- **WHEN** the Watch retries an add whose first attempt saved before the app was terminated
- **THEN** the retry returns the saved entry and no second edit is recorded

#### Scenario: Changed payload
- **WHEN** a command reuses an earlier operation ID with a different quantity
- **THEN** it fails with `This action identifier was already used for a different action.`

### Requirement: Add to cart
Adding a grocery to the cart SHALL record a private cart entry with a new generation, copying the grocery's requested quantity once, or the quantity the caller chose (unspecified or 1 to 99). Adding a grocery already in the cart SHALL record the operation and return the existing entry unchanged. Cart commands SHALL NOT change the shared grocery. Adding SHALL require an active grocery with resolved purchase rules and a home that permits publication.

#### Scenario: Quantity copied once
- **WHEN** `Eggs` has requested quantity 2 and the shopper adds it to the cart, then the household changes the request to 3
- **THEN** the cart quantity stays 2

#### Scenario: Grocery gone
- **WHEN** the grocery was cleared or archived, or its purchase rules are unresolved
- **THEN** adding fails with `This item is no longer available. Your saved cart is retained.`

#### Scenario: Home blocked
- **WHEN** the home is read-only, lost or blocked for publication
- **THEN** adding fails with `This change is retained privately and will not be sent to the home from an earlier membership.`

### Requirement: Add from a named store
When the caller names the store it is adding from (the Watch does), the add SHALL also require that the store still exists and is not archived, that the grocery is eligible at it, and that this shopper has not already purchased the grocery.

#### Scenario: Store no longer eligible
- **WHEN** the Watch adds `Milk` from `Costco` after `Milk` was restricted to `Safeway` on the iPhone
- **THEN** the add fails with `This cart entry changed. Review it and try again.` and `Milk` stays out of the cart

#### Scenario: Already purchased by me
- **WHEN** the Watch adds `Milk` from `Costco` after this shopper checked out `Milk` on the iPhone
- **THEN** the add fails with `This cart entry changed. Review it and try again.`

### Requirement: Remove and change cart quantity
Removing a cart entry or changing its quantity SHALL require the entry's current token (account, home, list, grocery, generation and edit evidence). A token that no longer matches SHALL be saved as a skipped outcome and SHALL never apply later, even when replayed. Cart quantity SHALL be unspecified or 1 to 99, checked before anything is saved. Setting the same quantity again SHALL still record an edit.

#### Scenario: Stale token
- **WHEN** another device changed the entry after this screen read it, and the user removes it here
- **THEN** the command fails with `This cart entry changed. Review it and try again.`

#### Scenario: Out of range
- **WHEN** a command sets cart quantity 0 or 100
- **THEN** it fails with `Quantity must be between 1 and 99, or unspecified.`

### Requirement: Remove and quantity work without home access
Remove and quantity changes SHALL succeed while the home is read-only, lost or blocked, because they change only the private cart.

#### Scenario: Remove while home is read-only
- **WHEN** the shopper's home access became read-only and they remove an entry
- **THEN** the entry leaves their cart

### Requirement: Concurrent cart edits converge
Cart edits for a grocery SHALL form a causal history, each naming the edits it follows. Among the latest concurrent edits, a remove SHALL win; otherwise the edit whose operation UUID string sorts last SHALL win. Only this account's edits SHALL count.

#### Scenario: Remove versus quantity
- **WHEN** the iPhone removes `Milk` offline while the Watch sets its quantity to 3, and both sync
- **THEN** `Milk` is not in the cart on either device

#### Scenario: Ancestors missing
- **WHEN** an edit arrives before the edits it depends on
- **THEN** reading the cart fails with `Cart changes are still arriving. Try again after synchronization.`

#### Scenario: Edit names itself as an ancestor
- **WHEN** an imported edit lists itself among its ancestors
- **THEN** reading fails with `Cart changes are still arriving. Try again after synchronization.`

#### Scenario: Inconsistent history
- **WHEN** imported edits form a cycle of two or more edits, or an edit is missing an ancestor its parent names
- **THEN** reading fails with `Some cart records conflict. Your saved data has been retained.`

#### Scenario: Invalid saved quantity
- **WHEN** a synced cart edit carries quantity 0 or above 99
- **THEN** reading fails with `Some cart records conflict. Your saved data has been retained.`

### Requirement: When personal carts are set up
Personal carts SHALL be set up while the app runs in account mode, whose stores always get a personal cart service; other specs' "personal carts are set up" and "a personal cart service exists" mean this. My cart and cart commands SHALL additionally need an open home. In local or retained-local mode (the device-local home) the app SHALL use the device-local cart in legacy-cart. There is no separate setup step.

#### Scenario: Device-local home
- **WHEN** the device-local home is open
- **THEN** Groceries uses the device-local `In cart` screen, not My cart

#### Scenario: Account mode
- **WHEN** an iCloud home is open in account mode
- **THEN** `In cart (N)` opens My cart

### Requirement: Cart entries outlive their source
A cart entry SHALL keep the title, notes, quantity, category, urgency and purchase rules saved with its latest edit after its catalog item, grocery or home disappears, and the owner SHALL still be able to remove it.

#### Scenario: Catalog item deleted
- **WHEN** a cart entry's catalog item is archived and its grocery cleared on another device
- **THEN** the entry stays in My cart with its saved title and can be removed

### Requirement: Unreadable household projection
If the household projection cannot be read, the cart SHALL still show its private entries with their saved details. Because their requests' state is unknown, entries SHALL NOT read `The original request is no longer available. Your cart entry is saved.`; they show no notices and cannot be checked out (`This item is no longer available. Your saved cart is retained.`).

#### Scenario: Unreadable household projection
- **WHEN** the household records cannot be read
- **THEN** My cart lists my entries, and an entry's `Cart item` sheet shows its title and notes without saying the request is gone

### Requirement: Entries show current household details
While the grocery exists in the home, an entry SHALL show the grocery's current title (the catalog item's name for a remembered grocery), notes, category, urgency and stores, but its quantity SHALL always come from the cart. The entry's request SHALL count as available only while the grocery exists, is not cleared or archived, and its purchase rules are resolved.

#### Scenario: Grocery renamed
- **WHEN** another member renames `Milk` to `Oat milk` in Catalog while `Milk` is in my cart with quantity 2
- **THEN** My cart shows `Oat milk` with `2×`

### Requirement: Already purchased notice
Every unretracted purchase receipt for an entry's grocery, from another shopper or from my own unrestored checkout, SHALL show one `Already purchased` notice on the entry, whether or not the receipt still fulfils the grocery; the entry SHALL stay in my cart with its quantity, offering `Buy anyway` and `Remove from my cart`. My own restored purchases SHALL never show as notices. Receipts still arriving without a payload SHALL be skipped. The purchaser's name SHALL NOT be shown.

#### Scenario: Partner bought it
- **WHEN** another shopper checks out `Milk` while `Milk` is in my cart
- **THEN** `Milk` leaves the Groceries list, stays in My cart, and its item sheet shows `Already purchased` with `Buy anyway`

#### Scenario: Restored purchase
- **WHEN** I undo my own purchase of `Milk` and the retraction has not yet reached the household
- **THEN** `Milk` shows no `Already purchased` notice

### Requirement: Cart commands commit locally first
A cart command SHALL return as soon as its private edit is saved, without waiting for presence or the household, and its result SHALL update the cart at once. A removal SHALL leave the presented cart as soon as it starts and return if its save fails. While a change to a grocery is pending, a second cart action for it SHALL be ignored. A read that started before a local edit SHALL be discarded and read again.

#### Scenario: Removal is immediate
- **WHEN** the user removes `Granola` from My cart
- **THEN** the row disappears before the save returns

#### Scenario: Double tap
- **WHEN** the user taps the cart action on `Eggs` twice before the first save returns
- **THEN** only one add is recorded

### Requirement: Cart reads keep the last complete view
My cart SHALL show `Loading cart…` (identifier `shopping.personalCart.loading`) until the first read finishes. A read whose household projection fails SHALL show the entries and the error text. After a complete read, a failed or partial read SHALL keep the entries, history and last household projections and show the error text. With no successful read, only the error text SHALL show. Failing to discover old entries or other homes' carts SHALL NOT fail the cart.

#### Scenario: Household record half imported
- **WHEN** a household record is still importing and the household projection fails to read
- **THEN** My cart lists my entries and shows the error text instead of `Your cart is empty in this view`

#### Scenario: Later read fails
- **WHEN** My cart has loaded `Milk` and a later read fails with `Cart changes are still arriving. Try again after synchronization.`
- **THEN** `Milk` stays listed and that text appears

### Requirement: My cart screen
`In cart (N)` on Groceries SHALL open a screen titled `My cart`, where N counts all my cart entries. My cart SHALL list every entry, whatever the Groceries store, store filters, category and Urgent filter; only its search field (prompt `Search groceries`, shared with Groceries) narrows it. It SHALL show the read-only home label when home-lifecycle's Read-only home context shows it (a saved cart shows `Saved cart home` instead), hide the tab bar, and refresh after every Core Data save.

#### Scenario: Empty view
- **WHEN** the cart has been read and no entry matches the search text
- **THEN** My cart shows `Your cart is empty in this view` and no Check out button

#### Scenario: Count follows filters
- **WHEN** my cart holds `Milk` (Any store) and `Soap` (only `Costco`) and the selected store is `Safeway`
- **THEN** Groceries shows `In cart (2)` and My cart lists `Milk` and `Soap`

#### Scenario: Category and Urgent filters
- **WHEN** Groceries filters to the Dairy category with Urgent only, and my cart holds a Normal `Soap` in Household
- **THEN** My cart still lists `Soap`

### Requirement: My cart rows and grouping
My cart SHALL group entries by category in Settings order, then archived categories, then categories the home no longer has, then `Uncategorized`; within a group, Urgent entries first, then by name. A row SHALL show what the grocery's Groceries row shows, with the cart's `N×`; a grocery no longer in the home shows its saved details. Rows SHALL have identifier `shopping.personalCart.item.<grocery UUID>` and open the `Cart item` sheet.

#### Scenario: Grouping
- **WHEN** my cart holds `Milk` (Dairy), `Apples` and `Bananas` (Produce, before Dairy in Settings) and a one-time `Batteries` with no category
- **THEN** My cart shows Produce with `Apples` then `Bananas`, then Dairy with `Milk`, then `Uncategorized` with `Batteries`

#### Scenario: Urgent first
- **WHEN** Produce holds `Apples` (Normal) and `Bananas` (Urgent) in my cart
- **THEN** `Bananas` is listed before `Apples`

#### Scenario: Same content as Groceries
- **WHEN** Costco is selected in Groceries and my cart holds an urgent `Granola` for Sam, Costco only, requested 4 and carted with quantity 2
- **THEN** its My cart row reads `Granola (Sam)` with the urgent symbol, the closed padlock, `Costco` and `2×`

#### Scenario: Grocery gone
- **WHEN** the grocery behind a cart entry was deleted
- **THEN** the row shows the entry's saved name, urgency and purchase rules, without a person or store symbol

### Requirement: Remove from My cart
Each My cart row SHALL offer a trailing swipe and an accessibility action named `Remove from cart`; a full swipe SHALL remove the entry. The row and its swipe action SHALL be disabled while a change to that entry is pending.

#### Scenario: Full swipe
- **WHEN** the user fully swipes `Granola` in My cart
- **THEN** the row disappears, `Your cart is empty in this view` shows if it was the last entry, and `Granola` returns to Groceries

#### Scenario: Remove failure restores row
- **WHEN** the user swipes `Remove from cart` and the save fails
- **THEN** the row returns and a toast reads `Couldn’t remove <title> from your cart. <error>`

### Requirement: Cart item sheet
Tapping a My cart row SHALL open a sheet titled `Cart item` showing the title, notes and, when the request is no longer available, `The original request is no longer available. Your cart entry is saved.` A `My quantity` section SHALL have a `Specify quantity` toggle and, when on, a stepper from 1 to 99 labelled with the quantity. The sheet SHALL end with `Remove from my cart`, which closes it once the entry is removed, and `Done`. Failures SHALL show the alert `Couldn’t update cart`.

#### Scenario: Specify quantity
- **WHEN** the user turns on `Specify quantity` for an entry with no quantity
- **THEN** the cart quantity becomes 1

#### Scenario: Unspecify quantity
- **WHEN** the user turns off `Specify quantity` for an entry with quantity 3
- **THEN** the cart quantity becomes unspecified and the row shows no `N×`

#### Scenario: Request gone
- **WHEN** the grocery behind the entry was cleared, archived or deleted
- **THEN** the sheet says `The original request is no longer available. Your cart entry is saved.`

### Requirement: Cart item controls wait for pending changes
In the `Cart item` sheet, the quantity controls SHALL be disabled while a quantity change is pending; `Remove from my cart` while a removal or quantity change is pending; and `Done` and swipe-to-dismiss while a removal, quantity change or checkout capture is pending.

#### Scenario: Quantity saving
- **WHEN** the user steps the quantity from 2 to 3 and the save has not returned
- **THEN** the stepper, toggle, `Remove from my cart` and `Done` are disabled until it returns

### Requirement: My cart removal haptic
Removing an entry from My cart, by swipe, VoiceOver action or the `Cart item` sheet's `Remove from my cart`, SHALL play a light haptic once the removal is saved, as removing from the cart on Groceries does. A failed removal SHALL play none.

#### Scenario: Swipe to remove
- **WHEN** the user swipes `Granola` out of My cart and the removal saves
- **THEN** the device plays a light haptic
