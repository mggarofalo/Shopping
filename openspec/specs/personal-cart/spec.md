# personal-cart Specification

## Purpose

Covers each shopper's private cart, owned by their iCloud account across iPhone and Watch: identity and account changes, cart commands and their conflict rules, Already purchased notices, advisory presence, the My cart screen and saved carts from other homes.

## Requirements

### Requirement: Shopper identity comes from the iCloud account
A personal cart SHALL belong to the authenticated iCloud account, never to a device, a Person record or an old cart flag. The account binding SHALL be the lowercase hex SHA-256 of `["shopping-account-v1", container, environment, recordName]`, so the same account in the same container and environment gets the same binding on every device. Each binding SHALL have its own store directory. An empty or default record name SHALL be rejected.

#### Scenario: Same account on iPhone and Watch
- **WHEN** the same iCloud account opens the app on an iPhone and an Apple Watch
- **THEN** both devices use the same account binding and see the same cart

#### Scenario: Different environment
- **WHEN** the same account uses a Development build and a Production build
- **THEN** the two builds have different bindings and separate carts

### Requirement: Account state handling
The app SHALL treat iCloud `noAccount` and `restricted` as sign-outs that invalidate the saved binding. Indeterminate answers (could not determine, temporarily unavailable, unknown, or a network failure) SHALL keep using a saved binding that is still valid, and SHALL NOT revive an invalidated one. A `CKAccountChanged` notification SHALL only trigger a re-check, and answers from an earlier lookup SHALL be ignored. A corrupt saved binding SHALL fail closed without removing stores.

#### Scenario: Offline launch
- **WHEN** the device is offline at launch and a valid binding is saved
- **THEN** the cart opens with the saved binding

#### Scenario: Signed out
- **WHEN** iCloud reports no account after the user signs out
- **THEN** the binding is invalidated, stays invalid after relaunch, and setup says `Sign in to iCloud to set up your personal cart.`

#### Scenario: Temporarily unavailable
- **WHEN** iCloud is temporarily unavailable and no valid binding is saved
- **THEN** the app says `Your iCloud account is temporarily unavailable. Try again later.`

### Requirement: Commands stay bound to their account
Every cart command SHALL fail with `Your account changed. Reopen your cart after account setup.` when the current account binding differs from the one the cart service started with, or from the token's binding. Private cart records SHALL only ever be inserted, by a context authorised for their binding, in the private store; updates and deletes SHALL be rejected.

#### Scenario: Account switched mid-session
- **WHEN** the user signs in to another iCloud account and taps a cart action from the old screen
- **THEN** the command fails and nothing is written to either account

### Requirement: Add to cart
Adding a grocery to the cart SHALL record a private cart entry with a new generation, copying the grocery's requested quantity once. Adding a grocery already in the cart SHALL return the existing entry unchanged. Cart commands SHALL NOT change the shared grocery.

#### Scenario: Quantity copied once
- **WHEN** `Eggs` has requested quantity 2 and the shopper adds it to the cart, then the household changes the request to 3
- **THEN** the cart quantity stays 2

#### Scenario: Grocery gone
- **WHEN** the grocery was cleared or its purchase rules are unresolved
- **THEN** adding fails with `This item is no longer available. Your saved cart is retained.`

#### Scenario: Home blocked
- **WHEN** the home is read-only, lost or blocked for publication
- **THEN** adding fails with `This change is retained privately and will not be sent to the home from an earlier membership.`

### Requirement: Remove and change cart quantity
Removing a cart entry or changing its quantity SHALL require the entry's current token (account, home, list, grocery, generation and edit evidence). A stale token SHALL be saved as a skipped outcome, and replaying it SHALL never apply later. Cart quantity SHALL be unspecified or 1 to 99. Another shopper's token SHALL NOT change my entry.

#### Scenario: Stale token
- **WHEN** another device changed the entry after this screen read it, and the user removes it here
- **THEN** the command fails with `This cart entry changed. Review it and try again.`

#### Scenario: Out of range
- **WHEN** a command sets cart quantity 0
- **THEN** it fails with `Quantity must be between 1 and 99, or unspecified.`

#### Scenario: Remove while home is read-only
- **WHEN** the shopper's home access became read-only and they remove an entry
- **THEN** the entry leaves their cart

### Requirement: Concurrent cart edits converge
Cart edits for a grocery SHALL form a causal history. Among concurrent latest edits, a remove SHALL win; otherwise the edit with the largest operation UUID SHALL win. Another owner's incomplete history SHALL NOT block my cart. If the household projection fails, the cart SHALL still show the private entries.

#### Scenario: Remove versus quantity
- **WHEN** the iPhone removes `Milk` offline while the Watch sets its quantity to 3, and both sync
- **THEN** `Milk` is not in the cart on either device

#### Scenario: Ancestors missing
- **WHEN** an edit arrives before the edits it depends on
- **THEN** reading the cart fails with `Cart changes are still arriving. Try again after synchronization.`

#### Scenario: Inconsistent history
- **WHEN** imported edits form a cycle
- **THEN** reading fails with `Some cart records conflict. Your saved data has been retained.`

### Requirement: Cart entries outlive their source
A cart entry SHALL keep its saved title, notes, quantity and rules after its catalog item, grocery or home disappears, and the owner SHALL still be able to remove it. While the grocery exists, the entry SHALL show its current title, notes, category, urgency and stores, but its quantity SHALL always come from the cart.

#### Scenario: Catalog item deleted
- **WHEN** a cart entry's catalog item is archived and its grocery cleared on another device
- **THEN** the entry stays in My cart with its saved title and can be removed

### Requirement: Already purchased notice
When a household purchase receipt applies to an entry in my cart, the entry SHALL stay in my cart with its quantity and SHALL show `Already purchased`, offering `Remove from my cart` or `Buy anyway`. A purchase by another shopper SHALL never remove my entry. My own restored purchases SHALL never show as notices. Receipts still arriving without a payload SHALL be skipped.

#### Scenario: Partner bought it
- **WHEN** another shopper checks out `Milk` while `Milk` is in my cart
- **THEN** `Milk` leaves the Groceries list, stays in My cart, and its item sheet shows `Already purchased` with `Buy anyway`

### Requirement: Advisory presence
Each grocery with cart activity SHALL publish an immutable household presence record with the shopper's quantity and whether the entry is removed, unless the home blocks publication. Other shoppers SHALL see `In cart: Another shopper` on that grocery row. Presence SHALL be advisory only: it SHALL never authorise a cart change, and a missing record SHALL never remove anything from a cart.

#### Scenario: Presence does not uncart
- **WHEN** a presence record for my entry is deleted from the household
- **THEN** my entry stays in my cart

### Requirement: Presence is batched
Presence SHALL be published in batches: the first change SHALL start a 2-second window that later changes do not extend. Failed records SHALL retry on the next change or refresh, with no idle retry loop.

#### Scenario: Rapid edits
- **WHEN** the shopper changes three cart entries within one second
- **THEN** their presence records are published together about 2 seconds after the first change

### Requirement: My cart screen
`In cart (N)` on Groceries SHALL open My cart, where N counts my entries visible under the current filters. My cart SHALL use the Groceries store, filters and search, group entries by category in Settings order then archived categories, and sort by title. Each row SHALL show the title, `N×` and notes; tapping it SHALL open the `Cart item` sheet. The bottom bar SHALL show `Check out (N)` for the visible entries and hide it when there are none.

#### Scenario: Empty view
- **WHEN** no cart entry matches the current store and filters
- **THEN** My cart shows `Your cart is empty in this view` and no Check out button

#### Scenario: Remove failure restores row
- **WHEN** the user swipes `Remove from cart` and the save fails
- **THEN** the row returns and a toast reads `Couldn’t remove <title> from your cart. <error>`

### Requirement: Cart item sheet
The `Cart item` sheet SHALL show the title and notes, a `My quantity` section with `Specify quantity` and a stepper from 1 to 99, each purchase notice with `Buy anyway`, `Remove from my cart` and `Done`. Controls SHALL be disabled while a change is pending.

#### Scenario: Specify quantity
- **WHEN** the user turns on `Specify quantity` for an entry with no quantity
- **THEN** the cart quantity becomes 1

#### Scenario: Request gone
- **WHEN** the grocery behind the entry no longer exists
- **THEN** the sheet says `The original request is no longer available. Your cart entry is saved.`

### Requirement: Saved carts from other homes
Every home and list that has my cart edits or checkouts SHALL remain reachable as a saved cart, even when that home is no longer available, without recreating the home. My cart SHALL link `Carts from other homes` when other saved carts have entries or history. The `Saved carts` list SHALL name each by its home, or `Saved Home` when the name cannot be resolved.

#### Scenario: Home deleted
- **WHEN** a home with items in my cart is deleted by its owner
- **THEN** the cart is still listed under Saved carts and its entries can be removed
