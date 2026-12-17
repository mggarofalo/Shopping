## MODIFIED Requirements

### Requirement: Failed saves are checked once, never retried
When a save fails, the Watch SHALL read its store once to learn whether the change was written, and SHALL NOT submit it again. If the change is there, no error SHALL be shown. If it is not, the Watch SHALL show the save's error under `Couldn’t update Shopping`, followed by ` Later changes to this item were not applied. Check your cart before trying again.` when later queued edits to the same item were dropped.

#### Scenario: Failed add
- **WHEN** an add fails and the read shows no cart entry
- **THEN** the item is back in groceries and an alert states the error

#### Scenario: Failed add keeps the quantity draft
- **WHEN** an add with quantity 4 fails and the shopper reopens the card
- **THEN** `Quantity to buy` shows 4

#### Scenario: Save that did commit
- **WHEN** a save reports an error but the read shows the change
- **THEN** the change stays and no alert remains

#### Scenario: Failed add with a dropped edit
- **WHEN** an add fails, the read shows no entry, and a quantity change was queued behind it
- **THEN** the alert is titled `Couldn’t update Shopping` and reads the add's error followed by `Later changes to this item were not applied. Check your cart before trying again.`
