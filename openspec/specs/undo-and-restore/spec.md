# undo-and-restore Specification

## Purpose

Covers how a shopper gets back a state they had: Undo for their own recent changes, and a notice with Restore when someone else's change replaced theirs. The user's condition for accepting lost offline edits was that the original state can be restored in the app.

## Requirements

### Requirement: Undo my recent changes
The app SHALL let the shopper undo changes made on this device, most recent first, back through at least the last 20. Undo SHALL cover adding, removing and editing listed items, carting and uncarting, checkout, and edits and deletions in the catalog and Settings.

#### Scenario: Undo a removal
- **WHEN** I remove `Milk` (quantity 2, Urgent) from the list and undo
- **THEN** `Milk` is back on the list with quantity 2 and Urgent

#### Scenario: Step back twice
- **WHEN** I cart `Milk`, then cart `Eggs`, then undo twice
- **THEN** both are back on my list and my cart is empty

### Requirement: Undo checkout
Undoing a checkout SHALL put every item it removed back on the Home's list with the quantity, notes, urgency and person it had, and back in my cart.

#### Scenario: Checkout undone
- **WHEN** I check out `Milk` (quantity 2) and `Eggs`, then undo
- **THEN** both are in my cart again, `Milk` with quantity 2, and both are listed for the other members as in my cart

### Requirement: Undo survives relaunch
Undo SHALL remain available for those changes after the app is quit and opened again, and while offline.

#### Scenario: Relaunch then undo
- **WHEN** I check out, force-quit the app, open it again and undo
- **THEN** the checked-out items are back in my cart

### Requirement: Undo restores only what it changed
Undo SHALL put back the values its change replaced and SHALL leave alone anything else changed since, by me or by another member. When the item was bought or removed and then listed again since my change, undo SHALL leave that newer listing as it is.

#### Scenario: Later edit by someone else is kept
- **WHEN** I change `Milk` to quantity 3, Alex then adds the note `whole`, and I undo my change
- **THEN** `Milk` has its earlier quantity and still has the note `whole`

#### Scenario: A newer listing is kept
- **WHEN** I set `Milk` to quantity 3 and Urgent, Alex checks it out, lists it again with quantity 5 and Urgent, and I undo my change
- **THEN** `Milk` is still listed with quantity 5 and Urgent

#### Scenario: Undoing my add does not remove a newer listing
- **WHEN** I add `Milk`, Alex checks it out and lists it again, and I undo my add
- **THEN** `Milk` is still on the list

### Requirement: Notice when my change was replaced
When another member's change replaces a value I set in one of my recent changes, the app SHALL show a notice naming the member, the item and what was not kept, with a `Restore` action. The notice SHALL stay until I dismiss it or use `Restore`.

#### Scenario: Offline edit loses
- **WHEN** I set `Milk` to quantity 3 while offline, Alex sets it to 1, and my phone syncs with Alex's value winning
- **THEN** my phone shows a notice that Alex changed `Milk` and my quantity was not kept, with `Restore`

#### Scenario: Notice stays
- **WHEN** the notice appears and I keep using the app without touching it
- **THEN** it is still shown after I switch screens and after a relaunch

### Requirement: Restore
`Restore` SHALL apply my replaced value again as a new change that syncs to every member, and SHALL dismiss the notice. It SHALL be undoable like any other change.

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

### Requirement: Undo leaves no cart entry without its item
After an undo, no cart SHALL hold an item that does not exist, and no member SHALL be shown `Already purchased` for an item the undo took off the list.

#### Scenario: Checkout undone after a one-time item expired
- **WHEN** I check out the one-time item `Candles`, it is discarded 7 days later, and I undo the checkout
- **THEN** my cart is empty

#### Scenario: Add undone while in Alex's cart
- **WHEN** I add `Milk`, Alex carts it, and I undo my add
- **THEN** `Milk` is in no cart and Alex sees no `Already purchased` notice for it

### Requirement: A change that cannot be saved is undone
When a change cannot be saved on the device, the app SHALL put back the state from before the change and SHALL say that the change was undone. After a relaunch the app SHALL show that same state, with the same Undo available.

#### Scenario: Save fails
- **WHEN** `Milk` is on my list, I add `Eggs`, and the save fails
- **THEN** I am told the change was undone, my list shows only `Milk`, and after a relaunch it still shows only `Milk` with Undo offering `Add Milk`

### Requirement: Undo names the change
The Undo control SHALL show what it will undo where there is room, and SHALL always say it to VoiceOver.

#### Scenario: Undo names the change
- **WHEN** I add `Milk`
- **THEN** the Undo control reads `Add Milk`

### Requirement: One undo step for one edit
Everything saved from the listed item's editor at once SHALL be one undo step. Stepping one item's quantity several times in a row in my cart SHALL be one undo step.

#### Scenario: Editor save undone at once
- **WHEN** `Oat milk` is listed with no category or quantity, I set category `Dairy` and quantity 2 in its editor, save, and undo once
- **THEN** `Oat milk` is listed under `Uncategorized` with no quantity

#### Scenario: Quantity steps undone at once
- **WHEN** `Eggs` is in my cart with quantity 12, I step its quantity up three times, and undo once
- **THEN** `Eggs` has quantity 12
