## ADDED Requirements

### Requirement: Listing the same item twice leaves one listing
When two members put the same item on the list before their devices have synced, every device SHALL end with the item listed once. A member who carted the item meanwhile SHALL still have it in their cart as an ordinary entry, without the Already purchased notice.

#### Scenario: Both list Milk offline
- **WHEN** Alex and I each add `Milk` to the list and cart it while offline, and both phones sync
- **THEN** `Milk` is listed once, is in both carts, and neither cart shows `Already purchased`

### Requirement: A deleted item is not brought back by a stale edit
When one member deletes a catalog item and another, not knowing, changes only that item's listing details, the item SHALL stay deleted on every device. When the other member renamed it, changed its category, stores or note, or put it on the list, the item SHALL be in the catalog again on every device.

#### Scenario: Quantity against a deletion
- **WHEN** I delete `Milk` and Alex, offline, sets its quantity to 2, and both sync
- **THEN** `Milk` is in neither catalog

#### Scenario: Listed against a deletion
- **WHEN** I delete `Tea`, which was off the list, and Alex, offline, adds `Tea` to the list, and both sync
- **THEN** `Tea` is in both catalogs and on both lists

## MODIFIED Requirements

### Requirement: Sync trouble is stated plainly
When the app cannot sync because iCloud is signed out, the device is signed in to a different iCloud account than the one the Home was joined with, storage is full or access to the Home was lost, it SHALL say which in plain words on the list screen, keep showing the data it has, and clear the message when the problem ends. While a different account is signed in the app SHALL send nothing to iCloud and fetch nothing from it.

#### Scenario: Signed out of iCloud
- **WHEN** I sign out of iCloud on my phone and open the app
- **THEN** the app says it cannot sync because iCloud is signed out

#### Scenario: Another account
- **WHEN** I sign in to a different iCloud account on my phone and open the app
- **THEN** the app says which problem it is, still shows my list, and the other account's iCloud data is unchanged
