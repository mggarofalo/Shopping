# sync Specification

## Purpose

Covers what a shopper can observe about data moving between devices: working offline, catching up, refreshing on demand, and what happens when two people change the same thing. The rule is simple on purpose: the later change wins, and `undo-and-restore` gives back what was lost. How sync is built is in `docs/design.md`.

## Requirements

### Requirement: Everything works offline
With no connection, every action the app offers on existing Home data SHALL work: adding, editing, carting, checking out, undoing, and editing the catalog and Settings. The app SHALL NOT block an action or show an error because it is offline.

#### Scenario: Shop in a dead zone
- **WHEN** I cart 5 items and check out with no connection
- **THEN** each step shows at once and no error appears

### Requirement: Offline changes are kept and sent
Changes made offline SHALL survive quitting the app and restarting the device, and SHALL reach the other members' devices after a connection returns, without any action from the shopper beyond opening the app.

#### Scenario: Relaunch before reconnecting
- **WHEN** I add `Milk` offline, force-quit the app, reconnect and open the app
- **THEN** `Milk` is on my list and, after sync, on Alex's

### Requirement: Pull to refresh
With a Home in iCloud, pulling down on the list, In my cart or the catalog SHALL fetch the other members' changes now, show a refresh indicator until the fetch ends, and keep the current rows on screen meanwhile. With no connection, the pull SHALL end without changing the rows and SHALL say the Home could not be reached. A list that is on the phone only SHALL offer no pull to refresh.

#### Scenario: Pull
- **WHEN** Alex has added `Eggs` and I pull down on the list while online
- **THEN** `Eggs` appears when the refresh indicator finishes

#### Scenario: Pull with no connection
- **WHEN** I pull down on the list with no connection
- **THEN** the rows stay as they were and I am told the Home could not be reached

### Requirement: Refresh on return
The app SHALL fetch changes each time it comes to the foreground, with no action from the shopper.

#### Scenario: Back from Messages
- **WHEN** Alex adds `Eggs` while my app is in the background and I return to it online
- **THEN** `Eggs` appears without my pulling to refresh

### Requirement: Same-named items collapse to one
When two members create a catalog item with the same name, ignoring case and surrounding spaces, before their devices have synced, every device SHALL end with one item of that name. One-time items are excepted.

#### Scenario: Both add Oat milk offline
- **WHEN** Alex and I each add a new item `Oat milk` while offline and both phones then sync
- **THEN** each catalog holds one `Oat milk` and each list shows one `Oat milk` row

### Requirement: Different details both survive
When two members change different details of the same item before syncing, both changes SHALL be kept on every device.

#### Scenario: Quantity and note
- **WHEN** I set `Milk` to quantity 3 and Alex sets its note to `whole`, each offline, and both sync
- **THEN** both phones show `Milk` with quantity 3 and the note `whole`

### Requirement: Same detail, later change wins
When two members change the same detail of the same item before syncing, every device SHALL end with the same value: the one that reached the Home last. The member whose value was replaced SHALL get the notice described in `undo-and-restore`.

#### Scenario: Two quantities
- **WHEN** I set `Milk` to 3 and Alex sets it to 1, each offline, and Alex's change reaches the Home last
- **THEN** both phones show quantity 1 and my phone shows the notice with `Restore`

### Requirement: A purchase is not undone by a stale edit
An edit made without knowledge of a checkout SHALL NOT put the checked-out item back on the list. Only adding the item again or undoing the checkout SHALL list it.

#### Scenario: Edit against a checkout
- **WHEN** Alex checks out `Milk` and I, offline and still seeing it listed, change its quantity, and both sync
- **THEN** `Milk` is off the list on both phones

### Requirement: Devices converge
After all devices of a Home have been online and refreshed with no further changes, they SHALL show the same list, carts, catalog, stores, categories, people and members.

#### Scenario: After a busy offline spell
- **WHEN** two phones and a Watch each make changes offline, then all reconnect and refresh
- **THEN** all three show the same list and the same carts

### Requirement: Sync trouble is stated plainly
When the app cannot sync because iCloud is signed out, the device is signed in to a different iCloud account than the one the Home was joined with, storage is full or access to the Home was lost, it SHALL say which in plain words in Settings, keep showing the data it has, and clear the message when the problem ends. It SHALL NOT present an alert or a sheet about it. While a different account is signed in the app SHALL send nothing to iCloud and fetch nothing from it.

#### Scenario: Signed out of iCloud
- **WHEN** I sign out of iCloud on my phone and open the app
- **THEN** my list is shown with no alert, and Settings says it cannot sync because iCloud is signed out

#### Scenario: Another account
- **WHEN** I sign in to a different iCloud account on my phone and open the app
- **THEN** Settings says which problem it is, the app still shows my list, and the other account's iCloud data is unchanged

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
