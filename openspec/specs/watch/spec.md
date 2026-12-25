# watch Specification

## Purpose

Covers the Apple Watch app: a shopping companion for use in the store. It shows the list for a chosen store and lets the shopper cart, uncart, check out and undo. It does not add items or manage the catalog. Two things are settled by the spike in `docs/design.md`: whether the Watch gets the Home with no action on the Watch, and whether it is promised to refresh with the iPhone out of range.

## Requirements

### Requirement: Needs a Home from the iPhone
With no Home, the Watch app SHALL say to set up on the iPhone and SHALL offer nothing else. Once I create or join a Home on my iPhone, the Watch SHALL show that Home.

#### Scenario: No Home
- **WHEN** I open the Watch app before creating or joining a Home
- **THEN** it tells me to set up on the iPhone

#### Scenario: Home appears
- **WHEN** I then create a Home on my iPhone and open the Watch app while it is online
- **THEN** the Watch shows that Home's list

### Requirement: List for a chosen store
The Watch SHALL show the Home's list for a store chosen on the Watch, or for all stores, using the same eligibility, category grouping and Urgent-first order as the iPhone. Its store choice SHALL be independent of the iPhone's and remembered on the Watch.

#### Scenario: Same items as the phone
- **WHEN** `Costco` is selected on both my iPhone and my Watch and both are in sync
- **THEN** both show the same items in the same order

### Requirement: Rows
A Watch row SHALL show the item's name, its quantity when set, an Urgent marking when Urgent, and the padlock when the chosen store is the only store the item may be bought at. Details that do not fit on the row SHALL be reachable by opening the item.

#### Scenario: Padlock on the Watch
- **WHEN** `Costco` is chosen and `Paper towels` is restricted to `Costco` alone
- **THEN** its Watch row shows the padlock

### Requirement: Cart and uncart
The shopper SHALL be able to move an item to their cart and take it out again from the Watch. Both SHALL show at once on the Watch and reach the shopper's iPhone and the other members through sync.

#### Scenario: Cart on the Watch
- **WHEN** I cart `Milk` on my Watch
- **THEN** `Milk` moves to my cart on the Watch at once and, after sync, on my iPhone

### Requirement: Check out and undo
The Watch SHALL offer `Check out` for my cart, with the same effect as on the iPhone, and SHALL offer Undo for changes made on the Watch, including checkout.

#### Scenario: Check out and undo on the Watch
- **WHEN** I check out on my Watch and then undo on my Watch
- **THEN** the items are back in my cart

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
