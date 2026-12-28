# watch Specification

## Purpose

Covers the Apple Watch app: a shopping companion for use in the store. It shows the list for a chosen store and lets the shopper cart, uncart, check out and undo. It does not add items or manage the catalog. Two things are settled by the spike in `docs/design.md`: whether the Watch gets the Home with no action on the Watch, and whether it is promised to refresh with the iPhone out of range.

## Requirements

### Requirement: Needs a Home from the iPhone
With no Home, the Watch app SHALL say to set up on the iPhone and SHALL offer nothing else. The Watch SHALL NOT create a Home, invite, remove a member or leave. Each time the Watch app becomes active with no Home, it SHALL look for the Home my iCloud account owns or has joined, and SHALL show it once found, with nothing for me to do on the Watch. When my account is no longer in the Home, the Watch SHALL go back to saying to set up on the iPhone.

#### Scenario: No Home
- **WHEN** I open the Watch app before creating or joining a Home
- **THEN** it tells me to set up on the iPhone

#### Scenario: Home appears
- **WHEN** I then create a Home on my iPhone and open the Watch app while it is online
- **THEN** the Watch shows that Home's list

#### Scenario: A member's Watch
- **WHEN** I join Alex's Home on my iPhone and open the Watch app while it is online
- **THEN** the Watch shows Alex's Home's list

#### Scenario: Not signed in
- **WHEN** I open the Watch app with no Home while iCloud is signed out or out of reach
- **THEN** it tells me to set up on the iPhone and shows no error

#### Scenario: Removed from the Home
- **WHEN** the owner removes me and I then open the Watch app online
- **THEN** the Watch tells me to set up on the iPhone

### Requirement: List for a chosen store
The Watch SHALL show the Home's list for a store chosen on the Watch, or for all stores, using the same eligibility, category grouping and order as the iPhone. Its store choice SHALL be independent of the iPhone's and remembered on the Watch.

#### Scenario: Same items as the phone
- **WHEN** `Costco` is selected on both my iPhone and my Watch and both are in sync
- **THEN** both show the same items in the same order

### Requirement: Cart and uncart
The shopper SHALL be able to move an item to their cart with one tap on its row in the Watch's list, and take it out again with one tap on its row in the Watch's cart. Both SHALL show at once on the Watch and reach the shopper's iPhone and the other members through sync.

#### Scenario: Cart on the Watch
- **WHEN** I tap `Milk` in the list on my Watch
- **THEN** `Milk` moves to my cart on the Watch at once and, after sync, on my iPhone

#### Scenario: Uncart on the Watch
- **WHEN** I tap `Milk` in my cart on my Watch
- **THEN** `Milk` is back on the Watch's list at once

### Requirement: Check out and undo
The Watch's cart SHALL offer `Check out` with the number of items it will take off the list, hidden when that number is 0, with the same effect as on the iPhone. Right after a checkout the Watch's cart SHALL offer one Undo control, shown as an icon, until I make another change or leave the cart. The Watch SHALL NOT show an Undo control anywhere else.

#### Scenario: Check out and undo on the Watch
- **WHEN** I check out on my Watch and then undo on my Watch
- **THEN** the items are back in my cart

#### Scenario: Undo goes when I leave
- **WHEN** I check out on my Watch, go back to the list and open my cart again
- **THEN** no Undo control is shown

### Requirement: Already purchased on the Watch
A cart entry for an item another member has bought SHALL show the Already purchased notice on the Watch with `Remove` and `Buy anyway`, as on the iPhone.

#### Scenario: Notice on the Watch
- **WHEN** `Milk` is in my cart and Alex checks it out
- **THEN** my Watch shows `Milk` in my cart as already purchased by Alex

### Requirement: Refresh on wrist raise
The Watch app SHALL fetch changes each time it becomes active. It SHALL show the rows it already has at once and update them in place when newer data arrives.

#### Scenario: Change made on the phone
- **WHEN** Alex adds `Eggs` while my Watch app is closed, and I then open it online
- **THEN** the Watch first shows the list it had and then shows `Eggs` without my doing anything

### Requirement: Works without a connection
With no connection, the Watch SHALL keep showing its last list and cart and SHALL accept cart, uncart, checkout and undo. Those changes SHALL be kept across a restart of the Watch app and sent when a connection returns.

#### Scenario: Offline trip
- **WHEN** I cart 3 items and check out on a Watch with no connection, and it later reconnects
- **THEN** those 3 items leave every member's list

### Requirement: No adding or catalog on the Watch
The Watch app SHALL NOT offer adding items, editing items, or managing the catalog, stores, categories, people or members.

#### Scenario: Read and shop only
- **WHEN** I look through every screen of the Watch app
- **THEN** there is no control to add or edit an item

### Requirement: Row contents
A Watch row SHALL show the item's name and its quantity when set. Under the name it SHALL show, when the item has them, its notes, its person, the members who have it in their carts and, for an item restricted to stores, the names of those stores. A row SHALL NOT show a padlock. The Watch SHALL NOT need a further screen to show an item's details.

#### Scenario: Restricted item on the Watch
- **WHEN** `Paper towels` is restricted to `Costco` alone and is listed with quantity 2
- **THEN** its Watch row shows `Paper towels`, the quantity 2 and `Costco`, and no padlock

#### Scenario: In another member's cart
- **WHEN** Alex has `Milk` in their cart
- **THEN** the `Milk` row on my Watch says it is in Alex's cart

### Requirement: Comes with the iPhone app
The Watch app SHALL be part of the iPhone app's build, so installing the iPhone app makes the Watch app available on the paired Watch with nothing bought or set up separately.

#### Scenario: One build
- **WHEN** I install a build of the iPhone app from TestFlight
- **THEN** the same build's Watch app can be installed on my paired Watch

### Requirement: My cart on the Watch
The Watch SHALL NOT ask which member I am. Once the Home knows which member my iCloud account is, the Watch's cart SHALL be that member's cart, the same one my iPhone shows.

#### Scenario: Same cart as my iPhone
- **WHEN** I cart `Milk` on my iPhone and then open the Watch app online
- **THEN** `Milk` is in my cart on the Watch
