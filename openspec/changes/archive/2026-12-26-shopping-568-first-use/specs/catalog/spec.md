## ADDED Requirements

### Requirement: Delete asks first
Deleting a catalog item SHALL ask for confirmation, SHALL remove the item from the catalog, the list and every cart. Cancelling the confirmation SHALL change nothing.

#### Scenario: Delete
- **WHEN** I delete `Milk`, which is on the list, and confirm
- **THEN** `Milk` is gone from the catalog and from the list

#### Scenario: Cancel
- **WHEN** I start deleting `Milk` and cancel the confirmation
- **THEN** `Milk` is still in the catalog and on the list

## MODIFIED Requirements

### Requirement: What a catalog item remembers
A catalog item SHALL remember its name, category, purchase rules and an item note. It SHALL NOT remember quantity, the listing note or the assigned person from any listing.

#### Scenario: Reused details
- **WHEN** `Coffee` has category `Pantry`, stores `Costco` and the item note `whole bean`, is checked out and is added again
- **THEN** the new row is under `Pantry`, ends with `Costco` and shows `whole bean`

## REMOVED Requirements

### Requirement: Delete a catalog item
**Reason**: Undo is offered only for a checkout, and a requirement that loses a scenario is restated under a new name.
**Migration**: See `Delete asks first`.
