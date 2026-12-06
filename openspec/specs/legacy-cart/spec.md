# legacy-cart Specification

## Purpose

Covers the device-local cart used before personal carts are set up, its Clear carted checkout, the retirement of those commands after setup, and the explicit review that turns old cart flags into personal cart entries.

## Requirements

### Requirement: Device-local cart before personal carts
Before personal carts are set up, the cart SHALL be a flag on each shared grocery in the device's local store. `In cart (N)` SHALL open an `In cart` list that uses the Groceries store, filters, search and category grouping. Moving a grocery into the cart SHALL stamp it with a time later than every other carted grocery in the list.

#### Scenario: Move to cart in a local home
- **WHEN** a device without personal carts moves `Eggs` to the cart
- **THEN** `Eggs` leaves Groceries and appears in In cart

#### Scenario: Empty cart
- **WHEN** nothing is carted
- **THEN** In cart shows `Nothing in cart`

#### Scenario: Filters hide the cart
- **WHEN** groceries are carted but the filters hide all of them
- **THEN** In cart shows `No matching cart items` with `Your filters may hide items already in the cart.` and `Reset filters`

### Requirement: Clear carted with a captured preview
`Checkout N items` (or `Checkout 1 item`) SHALL capture only the carted groceries visible in In cart and show a `Checkout` sheet listing them under `Items (N)` in category order. Confirming SHALL record one clear operation and clear each captured grocery that is still in the list, still carted and still at its captured revision, skipping the rest. Reapplying the same capture SHALL clear nothing more. Clearing SHALL NOT delete catalog data.

#### Scenario: Change after preview
- **WHEN** one of three previewed groceries is edited on another device before confirm
- **THEN** two are cleared and the toast reads `Checked out 2; skipped 1 changed items` with `Undo`

#### Scenario: Home changed during preview
- **WHEN** the user switches home while the Checkout sheet is open
- **THEN** the sheet says `Return to the household and list where this preview was created to continue.` and confirm is disabled

### Requirement: Legacy cart commands retire with personal carts
After personal carts are set up for a store, every legacy cart command SHALL fail with `legacyCartRetired`: carting, uncarting, preparing or applying Clear carted, a carted-filter read, and adding a catalog item straight to the cart. The legacy cart flag and timestamp SHALL remain untouched as review evidence and SHALL NOT hide groceries.

#### Scenario: Old flag after setup
- **WHEN** a grocery still has the old cart flag after personal carts are set up
- **THEN** it shows on Groceries like any other outstanding grocery

### Requirement: Old cart entries need explicit review
Each time the personal store opens, every active grocery with the old cart flag SHALL get one review entry, created only if missing, holding its title, old quantity, one-time flag and cart time. No owner SHALL be inferred from the flag, a Person or the device. My cart SHALL link `Review old cart entries` while entries are pending for the selected home.

#### Scenario: Unattributed after setup
- **WHEN** a device with three carted groceries sets up personal carts
- **THEN** My cart is empty and `Review old cart entries` lists the three groceries

#### Scenario: Review screen
- **WHEN** the user opens `Old cart entries`
- **THEN** it says `Claim your old cart entries or discard their cart status.` and each entry offers `Claim as mine` and `Discard old cart status`, or the screen shows `No old cart entries to review`

### Requirement: Claim and discard decisions
`Claim as mine` SHALL add the grocery to the current shopper's cart with the old quantity, unless it is already there, and record the claim for this account. `Discard old cart status` SHALL record the discard without changing the grocery or the catalog. A claim SHALL win over a discard, including across devices. Once one decision is recorded, the other SHALL fail; repeating the same decision SHALL be harmless. Another account's claim SHALL NOT be claimable.

#### Scenario: Claim
- **WHEN** the user taps `Claim as mine` on an entry with old quantity 2
- **THEN** the grocery enters their cart with quantity 2 and a toast reads `Claimed as mine`

#### Scenario: Concurrent decisions
- **WHEN** one device claims an old entry and another discards it offline, then both sync
- **THEN** the entry resolves as claimed

### Requirement: Earlier clear history stays recoverable
Clear operations from before personal carts SHALL stay reachable through `Earlier cleared groceries`. Restoring them SHALL return demand to the shared list without creating personal cart ownership, and SHALL NOT replace a newer occurrence.

#### Scenario: Restore earlier clear
- **WHEN** the user restores an earlier clear after setting up personal carts
- **THEN** the groceries return to the list and no cart entry is created
