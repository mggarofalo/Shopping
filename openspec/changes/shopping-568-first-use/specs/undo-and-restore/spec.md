## ADDED Requirements

### Requirement: Undo keeps later changes
Undoing a checkout SHALL put back only what that checkout removed and SHALL leave alone anything changed since by another member. When an item was listed again since my checkout, undo SHALL leave that newer listing as it is.

#### Scenario: A newer listing is kept
- **WHEN** I check out `Milk` (quantity 3), Alex lists it again with quantity 5, and I undo my checkout
- **THEN** `Milk` is still listed with quantity 5

## MODIFIED Requirements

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

### Requirement: Restore
`Restore` SHALL apply my replaced value again as a new change that syncs to every member, and SHALL dismiss the notice.

#### Scenario: Restore my quantity
- **WHEN** I tap `Restore` on the notice about `Milk`
- **THEN** `Milk` has quantity 3 on my phone and, after sync, on Alex's

### Requirement: A change that cannot be saved is undone
When a change cannot be saved on the device, the app SHALL put back the state from before the change and SHALL say that the change was undone. After a relaunch the app SHALL show that same state.

#### Scenario: Save fails
- **WHEN** `Milk` is on my list, I add `Eggs`, and the save fails
- **THEN** I am told the change was undone, my list shows only `Milk`, and after a relaunch it still shows only `Milk`

## REMOVED Requirements

### Requirement: Undo my recent changes
**Reason**: The user asked for no Undo control in ordinary use: "once I added something and deleted it, I have an undo option visible everywhere which is bad UX. not clear to me that I need undo at all tbh."
**Migration**: Undo is offered only for a checkout, right after it, in In my cart.

### Requirement: Undo survives relaunch
**Reason**: Undo is offered only right after a checkout, until the next change or until I leave In my cart, so it is not offered after a relaunch.
**Migration**: None.

### Requirement: Undo leaves no cart entry without its item
**Reason**: Its scenarios need an undo long after the change or an undo of an add, and neither is offered now.
**Migration**: None.

### Requirement: Undo names the change
**Reason**: The one Undo control left is an icon, as the user asked: undo "should be an icon if visible, not text". VoiceOver still hears what it undoes.
**Migration**: None.

### Requirement: One undo step for one edit
**Reason**: Edits are no longer undone by the shopper.
**Migration**: None.

### Requirement: Undo restores only what it changed
**Reason**: Undo is offered only for a checkout, so the scenarios about undoing an edit or an add go.
**Migration**: See `Undo keeps later changes`.
