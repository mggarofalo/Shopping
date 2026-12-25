## MODIFIED Requirements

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

## ADDED Requirements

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
