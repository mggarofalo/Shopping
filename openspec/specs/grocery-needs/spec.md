# grocery-needs Specification

## Purpose

Covers the data rules for grocery needs on the shared list: remembered and one-time needs, quantity, urgency, notes and person, lifecycle and revisions, adding and re-adding, remembering a one-time need, removal and undo, and safety against duplicate or ambiguous imported records.

## Requirements

### Requirement: Remembered and one-time needs
A grocery need SHALL be either remembered or one-time, stored as its kind when it is created. A remembered need SHALL link to a catalog item and take its name, category and purchase rules from that item. A one-time need SHALL have no catalog item and SHALL own its title, category and purchase rules. A one-time need SHALL NOT create catalog items, suggestions, templates or learned defaults, and SHALL stay one-time unless the user explicitly remembers it. Equal names SHALL NOT merge needs.

#### Scenario: One-time need stays out of Catalog
- **WHEN** the user adds a one-time `Birthday candles`
- **THEN** the grocery appears on the list and no catalog item named `Birthday candles` exists

### Requirement: New need defaults
A new need SHALL get a fresh occurrence UUID, no quantity, empty notes, urgency `Normal`, no person, revision 0 and an active lifecycle.

#### Scenario: Fresh need
- **WHEN** a remembered need is created from Catalog
- **THEN** it has no quantity, urgency Normal and no person

### Requirement: Quantity
A need's quantity SHALL be either unset or a whole number from 1 to 99. Commands SHALL reject other values with `invalidQuantity`. Quantity text SHALL be valid when it is blank or contains only ASCII digits whose value is 1 to 99, leading zeros included.

#### Scenario: Out of range
- **WHEN** a command sets quantity 100
- **THEN** it fails with `invalidQuantity` and the need is unchanged

#### Scenario: Clearing quantity
- **WHEN** the user clears the quantity field and saves
- **THEN** the need has no quantity

### Requirement: Urgency belongs to the need
A need's urgency SHALL be `Normal` or `Urgent`. Urgency SHALL be stored on the need and never on the catalog item, so a new occurrence of the same item SHALL start `Normal` unless the caller asks for `Urgent`.

#### Scenario: Urgency not remembered
- **WHEN** an Urgent need for `Milk` is cleared and `Milk` is added again
- **THEN** the new need is Normal

### Requirement: Purchase notes and person
A need SHALL have its own trimmed purchase notes, separate from the catalog item's notes. A need MAY be assigned to one active person in the same home. Assignment SHALL belong to the occurrence: a new occurrence SHALL NOT inherit the earlier assignee.

#### Scenario: Assignment not inherited
- **WHEN** a need assigned to Alex is cleared and the same item is added again
- **THEN** the new need has no person

### Requirement: Need lifecycle and revisions
A need SHALL be active, cleared (archived by an operation that can be undone) or archived (not undoable). Every edit SHALL require an active need and increase its revision by 1. Clearing SHALL require the exact revision the caller captured and room for two more increments, so that undo can also advance. A revision that cannot advance SHALL refuse the change. Commands SHALL report any lifecycle or revision mismatch as `scopeChanged` and SHALL write nothing.

#### Scenario: Stale revision
- **WHEN** the user removes a need using revision 4 but another device already advanced it to 5
- **THEN** the remove fails with `scopeChanged` and no clear operation is recorded

### Requirement: One active remembered need per catalog item
A normal add of a catalog item SHALL reuse the item's existing active need instead of creating a second one. After the need is cleared, adding the item SHALL create a new occurrence with a new UUID, fresh need defaults and the item's saved purchase rules. An archived catalog item SHALL NOT create new demand (`itemArchived`). With personal carts set up, a need fulfilled by a household checkout SHALL NOT count as active for this rule.

#### Scenario: Re-add while active
- **WHEN** `Milk` is already on the list and the user chooses `Milk` in Add to Groceries
- **THEN** no new need is created and the existing `Milk` need opens in the editor

#### Scenario: Re-add after clearing
- **WHEN** `Milk` was cleared and the user adds `Milk` again
- **THEN** a new need with a new UUID appears and an undo of the old clear cannot replace it

### Requirement: Create a remembered grocery
Creating a remembered grocery from the editor SHALL create the catalog item and its need in one save, or neither. When the normalised name matches an existing catalog item, archived ones included, the save SHALL fail with a name collision unless the user explicitly chooses `Create distinct item`.

#### Scenario: Name collision
- **WHEN** the catalog has `Greek Yogurt` and the user saves a new remembered `greek  yogurt`
- **THEN** nothing is saved and the editor says `A remembered item already has this name. Choose an existing match above or explicitly create a distinct item.`

### Requirement: Create a one-time grocery
Adding a one-time grocery SHALL trim its title and reject a blank title with `invalidName`. Its stores SHALL belong to the home with at least one active store unless `Any store` is set or no store is chosen. Its category and person SHALL be active.

#### Scenario: Blank title
- **WHEN** the user saves a one-time grocery named `"   "`
- **THEN** the save fails and the editor says `Enter an item name.`

### Requirement: Save edits atomically
Saving a remembered need SHALL update the catalog item (name, item notes, category, purchase rules) and the need (quantity, purchase notes, urgency, person) in one save, increasing both revisions. Saving a one-time need SHALL change only the need. A rejected save SHALL leave both the catalog item and the need unchanged. An archived category SHALL be accepted only when it is the item's current category.

#### Scenario: Denied composite save
- **WHEN** a remembered save fails because the chosen store was archived meanwhile
- **THEN** neither the catalog item nor the need changes

### Requirement: Remember a one-time need
The user SHALL be able to turn a one-time need into a remembered one only through an explicit `Remember` action, choosing `Create new` or `Use existing`. `Use existing` SHALL link the need to the chosen catalog item without changing that item. When the chosen item already has an active need, the command SHALL fail with an active-need conflict and keep both needs unchanged.

#### Scenario: Create new
- **WHEN** the user remembers one-time `Birthday candles` with `Create new`
- **THEN** a catalog item is created from the edited name, category, purchase rules and item notes, and the same need becomes remembered with its quantity, notes and urgency kept

#### Scenario: Use existing with active demand
- **WHEN** the user remembers one-time `milk` as the existing `Milk`, which is already on the list
- **THEN** nothing changes and the editor says `That Catalog item is already on the current list. Both items were kept; you can view the existing item or choose another Catalog item.`

### Requirement: Remove with recovery
Removing a need SHALL clear it under a new clear operation that records the need's captured revision, without asking for confirmation. Removing SHALL NOT delete catalog data. The clear operation SHALL survive relaunch.

#### Scenario: Remove keeps catalog
- **WHEN** the user removes the `Milk` need
- **THEN** `Milk` leaves the list and stays in Catalog

### Requirement: Undo restores only untouched needs
Undoing a clear operation SHALL restore a captured need only when that operation cleared it, its revision is still the captured revision + 1, it is still in the same home and list, and, for a remembered need, no other active need for the same item exists. Undo SHALL return the number restored. It SHALL fail with `scopeChanged` for another home or list, and SHALL change nothing when the operation's snapshot is missing.

#### Scenario: Undo after re-add
- **WHEN** the user removes `Milk`, adds `Milk` again, then undoes the removal
- **THEN** nothing is restored and only the newer `Milk` need is active

#### Scenario: Undo after relaunch
- **WHEN** the user removes a one-time grocery, quits the app, relaunches and restores it from Recently cleared
- **THEN** the same one-time grocery returns with its title, category, stores, quantity and notes

### Requirement: Ambiguous identities fail closed
Commands and projections SHALL refuse to act when a need, catalog item or store ID is the all-zero UUID or matches more than one record, reporting `invalidOccurrenceIdentity`, `invalidCatalogIdentity` or `invalidStoreIdentity` instead of writing to an arbitrary record.

#### Scenario: Duplicate occurrence ID
- **WHEN** two imported needs share one UUID and the user edits that need
- **THEN** the edit fails and neither copy changes

### Requirement: Duplicate active needs are exposed, not merged
When imports leave more than one active remembered need for the same catalog item, the app SHALL report each candidate's ID, quantity, urgency, notes and revision without changing any of them. Quantities SHALL NOT be summed. A normal add for that item SHALL fail with `activeRememberedNeedDuplicates`.

#### Scenario: Divergent duplicates
- **WHEN** two active `Milk` needs exist with quantities 2 and 3
- **THEN** both remain with quantities 2 and 3 across relaunch

### Requirement: Identical imported copies are reconciled
On iCloud account stores, after persistent history is processed, the app SHALL delete extra physical copies of a need that share one UUID, keeping the copy with the lowest CloudKit record name, only when every attribute and relationship is equal, every copy has a distinct record in one zone, and the latest CloudKit import and export both finished successfully after every copy's last change. Otherwise it SHALL leave all copies and retry later.

#### Scenario: Copies still differ
- **WHEN** two copies of one need differ in notes
- **THEN** both copies are kept

### Requirement: Demand evidence is recorded with each change
Each need insert, and each change to its revision, quantity, notes, urgency, lifecycle, title, kind, item, list, one-time rules or person, SHALL write a household demand record in the same save. A catalog rule change or store archive SHALL write demand records for the affected active needs. A new remembered need SHALL record which earlier archived or fulfilled occurrences of the same item it replaces.

#### Scenario: Quantity change
- **WHEN** the user changes a need's quantity from 2 to 3
- **THEN** the same save writes a demand record carrying the new revision
