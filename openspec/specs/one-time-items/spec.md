# one-time-items Specification

## Purpose

Covers items bought once and not kept: things the household does not want cluttering the catalog or coming back as suggestions. A one-time item behaves like any other listed item on the list, in carts and at checkout.

## Requirements

### Requirement: Add a one-time item
While adding, the shopper SHALL be able to mark a new item as one-time. A one-time item SHALL be listed like any other item, with the same listing details, category and purchase rules available, both while adding and afterwards in the listed item's editor.

#### Scenario: Listed like any other
- **WHEN** I add `Birthday candles` as one-time with category `Party`
- **THEN** `Birthday candles` is on every member's list under `Party`

#### Scenario: Category set afterwards
- **WHEN** `Birthday candles` was added as one-time with no category, and I open its editor on the list, choose `Party` and save
- **THEN** `Birthday candles` is listed under `Party` and is still not in the catalog

### Requirement: Kept out of the catalog and suggestions
A one-time item SHALL NOT appear in the catalog and SHALL NOT be offered as a match in the add field, before or after it is bought.

#### Scenario: Not suggested
- **WHEN** `Birthday candles` was added as one-time and I type `Birth` in the add field
- **THEN** no `Birthday candles` match is offered

### Requirement: Independent identity
Each one-time item SHALL be its own item. Two one-time items with the same name SHALL both stay on the list, and a one-time item SHALL NOT merge with a catalog item of the same name.

#### Scenario: Same name twice
- **WHEN** Alex and I each add a one-time `Gift card`
- **THEN** the list shows two `Gift card` rows

### Requirement: Promote to the catalog
The shopper SHALL be able to promote a one-time item to the catalog. Promotion SHALL happen only by that explicit action. After promotion the item SHALL behave as a catalog item and keep its place on the list.

#### Scenario: Promote
- **WHEN** I promote the listed one-time item `Sparkling water`
- **THEN** `Sparkling water` is in the catalog and still on the list as one row

### Requirement: Cart, checkout and undo
A one-time item SHALL be carted, checked out and restored by undo exactly as a catalog item is.

#### Scenario: Checkout undone
- **WHEN** I check out the one-time item `Birthday candles` and then undo
- **THEN** `Birthday candles` is back in my cart

### Requirement: Bought one-time items do not accumulate
A one-time item that was checked out and not restored SHALL be discarded 7 days after its purchase, at the next launch or return to the foreground. Until then undo SHALL still be able to restore it.

#### Scenario: Discarded
- **WHEN** a one-time item was checked out 8 days ago and never restored
- **THEN** it no longer exists anywhere in the app

#### Scenario: Discarded without a relaunch
- **WHEN** a one-time item was checked out, the app stays running for 8 days, and I return to it
- **THEN** the item no longer exists anywhere in the app

### Requirement: Removing a one-time item discards it
Removing a one-time item from the list SHALL discard it, because it has no place in the catalog to return to. Undo SHALL bring it back onto the list as it was.

#### Scenario: Removed and undone
- **WHEN** I remove the one-time item `Birthday candles` from the list and then undo
- **THEN** after the removal it exists nowhere in the app, and after the undo it is on the list again
