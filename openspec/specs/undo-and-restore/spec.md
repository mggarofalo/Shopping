# undo-and-restore Specification

## Purpose

Covers how a shopper gets back a state they had: Undo for the checkout just made, a notice with Restore when someone else's change replaced theirs, and what happens to a change that could not be saved. The user's condition for accepting lost offline edits was that the original state can be restored in the app.

## Requirements

### Requirement: Undo checkout
Right after a checkout, In my cart SHALL offer one Undo control, shown as an icon, until I make another change or leave In my cart. Undoing a checkout SHALL put every item it removed back on the Home's list with the quantity, notes and person it had, and back in my cart. The app SHALL NOT show an Undo control anywhere else.

#### Scenario: Checkout undone
- **WHEN** I check out `Milk` (quantity 2) and `Eggs`, then undo
- **THEN** both are in my cart again, `Milk` with quantity 2, and both are listed for the other members as in my cart

#### Scenario: Undo goes when I leave
- **WHEN** I check out, switch to the list and come back to In my cart
- **THEN** no Undo control is shown

#### Scenario: No Undo after other changes
- **WHEN** I add `Milk` and then remove it from the list
- **THEN** no Undo control is shown on the list, In my cart, the catalog or Settings

### Requirement: Notice when my change was replaced
When another member's change replaces a value I set in one of my recent changes, the app SHALL show a notice at the top of the list naming the member, the item and what was not kept, with a `Restore` action. The notice SHALL stay until I dismiss it or use `Restore`.

#### Scenario: Offline edit loses
- **WHEN** I set `Milk` to quantity 3 while offline, Alex sets it to 1, and my phone syncs with Alex's value winning
- **THEN** the top of my list shows a notice that Alex changed `Milk` and my quantity was not kept, with `Restore`

#### Scenario: Notice stays
- **WHEN** the notice appears and I keep using the app without touching it
- **THEN** it is still shown after I switch screens and after a relaunch

### Requirement: Restore
`Restore` SHALL apply my replaced value again as a new change that syncs to every member, and SHALL dismiss the notice.

#### Scenario: Restore my quantity
- **WHEN** I tap `Restore` on the notice about `Milk`
- **THEN** `Milk` has quantity 3 on my phone and, after sync, on Alex's

### Requirement: No notice without a loss
The app SHALL NOT show the notice when another member changed a different detail of the same item, or set the same value I did. It SHALL NOT show the notice for a detail of a listing that has since been replaced by a new listing, for an item I bought or removed that was listed again, or because someone bought an item.

#### Scenario: Different details
- **WHEN** I set `Milk` to quantity 3 while offline and Alex sets its note to `whole`
- **THEN** after sync `Milk` has quantity 3 and the note `whole`, and no notice is shown

#### Scenario: Listed again after my checkout
- **WHEN** I check out `Milk` and Alex adds `Milk` to the list again
- **THEN** no notice is shown and `Milk` stays on the list

#### Scenario: Bought again after my checkout
- **WHEN** I check out `Milk`, Alex lists it again and checks it out
- **THEN** no notice is shown

#### Scenario: My edit was to a listing that is gone
- **WHEN** I set `Milk` to quantity 3, Alex checks it out and lists it again
- **THEN** no notice is shown and the new listing has no quantity

### Requirement: A change that cannot be saved is undone
When a change cannot be saved on the device, the app SHALL put back the state from before the change and SHALL say that the change was undone. After a relaunch the app SHALL show that same state.

#### Scenario: Save fails
- **WHEN** `Milk` is on my list, I add `Eggs`, and the save fails
- **THEN** I am told the change was undone, my list shows only `Milk`, and after a relaunch it still shows only `Milk`

### Requirement: Undo keeps later changes
Undoing a checkout SHALL put back only what that checkout removed and SHALL leave alone anything changed since by another member. When an item was listed again since my checkout, undo SHALL leave that newer listing as it is.

#### Scenario: A newer listing is kept
- **WHEN** I check out `Milk` (quantity 3), Alex lists it again with quantity 5, and I undo my checkout
- **THEN** `Milk` is still listed with quantity 5
