# grocery-needs Specification

## Purpose

Covers the data rules for grocery needs on the shared list: remembered and one-time needs, new-need defaults, quantity, urgency, notes and person, lifecycle and revisions, adding and re-adding, saving from the item editor, remembering a one-time need, removal and undo, and household demand evidence. Duplicate and ambiguous imported records are in need-identity-safety; store availability is in store-eligibility; screen layout and copy not tied to a need rule are in grocery-list and catalog. The editor's controls and its complete list of error messages are in grocery-item-editor; where a rule here names the message it produces, grocery-item-editor's Editor errors keep the draft is the list to change with it.

## Requirements

### Requirement: Remembered and one-time needs
A grocery need SHALL be either remembered or one-time, and every creation path SHALL store its kind when it inserts the need. A remembered need SHALL link to a catalog item and take its name, category and purchase rules from that item. A one-time need SHALL have no catalog item and SHALL own its title, category and purchase rules. Equal names SHALL NOT merge needs.

#### Scenario: Equal names stay separate
- **WHEN** the list has a one-time `Milk` and the user adds the catalog item `Milk`
- **THEN** both needs stay on the list as separate rows

### Requirement: One-time needs teach nothing
A one-time need SHALL NOT create catalog items, suggestions, templates or learned defaults, and SHALL stay one-time unless the user explicitly remembers it. Removing and restoring a one-time need SHALL NOT change this.

#### Scenario: One-time need stays out of Catalog
- **WHEN** the user adds a one-time `Birthday candles`, removes it and restores it
- **THEN** the grocery is on the list and no catalog item or suggestion named `Birthday candles` exists

### Requirement: Unresolved needs are never treated as one-time
A need whose stored kind is neither remembered nor one-time, or a remembered need whose catalog item has not arrived, SHALL be unresolved. It SHALL NOT use one-time purchase rules, SHALL NOT be offered `Remember this item`, and SHALL follow the unresolved rules in store-eligibility.

#### Scenario: Unknown imported kind
- **WHEN** an imported need has an unknown kind, no catalog item and one-time store fields set
- **THEN** it appears only when no store is selected and its one-time stores are ignored

### Requirement: New need defaults
A new need SHALL get a fresh occurrence UUID, revision 0, an active lifecycle, no legacy cart flag and urgency `Normal` unless its creation path asks for `Urgent`. A need created in the item editor (`Add item`) SHALL take the editor's quantity, notes, urgency and person.

#### Scenario: Fresh need from the editor
- **WHEN** the user adds `Milk` in the editor without a quantity, person or urgency
- **THEN** the new need has no quantity, urgency Normal and no person

### Requirement: Catalog adds seed the need from the item
A need created by choosing a catalog suggestion in the editor, by Add to Groceries or by Add to list in Catalog SHALL have no quantity, SHALL start with empty purchase notes, and SHALL be assigned to the person chosen on that screen, if any. Add to Groceries opened while `Urgent only` is on SHALL create a need only through `Create “<name>”`, and that need SHALL be `Urgent`; choosing an existing item there only focuses its Urgent need (see Suggestion choice).

#### Scenario: Catalog notes seed purchase notes
- **WHEN** the catalog item `Coffee` has notes `Decaf only` and the user adds it from Add to Groceries
- **THEN** the new need's purchase notes are empty and the item's notes are still `Decaf only`

#### Scenario: Urgent-only add
- **WHEN** `Urgent only` is on and the user creates the new item `Bread` with `Create “Bread”` in Add to Groceries
- **THEN** the new `Bread` need is Urgent

### Requirement: Quantity values
A need's quantity SHALL be either unset or a whole number from 1 to 99. Commands SHALL reject other values with `invalidQuantity` before writing anything, and the editor SHALL then say `Enter a quantity from 1 to 99, or clear it.`

#### Scenario: Out of range
- **WHEN** a command sets quantity 100
- **THEN** it fails with `invalidQuantity` and the need is unchanged

### Requirement: Quantity field
The quantity field (identifier `shopping.grocery.quantity`, placeholder `Optional`) SHALL accept text only when it is empty or contains only ASCII digits whose value is 1 to 99, leading zeros included; spaces are not empty. Other text SHALL show `Use a number from 1 to 99, or leave blank.` and SHALL disable Save. A non-empty field SHALL show `Clear quantity` (identifier `shopping.grocery.quantity.clear`).

#### Scenario: Leading zeros
- **WHEN** the user types `07` in the quantity field and saves
- **THEN** the need's quantity is 7

#### Scenario: Clearing quantity
- **WHEN** the user taps `Clear quantity` and saves
- **THEN** the need has no quantity

#### Scenario: Invalid text
- **WHEN** the user types `100`
- **THEN** the field shows `Use a number from 1 to 99, or leave blank.` and Save is disabled

### Requirement: Urgency belongs to the need
A need's urgency SHALL be `Normal` or `Urgent`. Urgency SHALL be stored on the need and never on the catalog item, so a new occurrence of the same item SHALL start `Normal` unless its creation path asks for `Urgent`. Focusing an existing need from a suggestion SHALL NOT change its urgency.

#### Scenario: Urgency not remembered
- **WHEN** an Urgent need for `Milk` is removed and `Milk` is added again
- **THEN** the new need is Normal

#### Scenario: Focusing keeps urgency
- **WHEN** `Milk` is Urgent on the list and the user chooses the `Milk` suggestion in Add item
- **THEN** the existing `Milk` need opens in the editor and is still Urgent

### Requirement: Purchase notes
A need SHALL have its own purchase notes, trimmed of leading and trailing whitespace and newlines, separate from the catalog item's notes. Editing a need's notes SHALL NOT change the catalog item's notes.

#### Scenario: Notes stay on the need
- **WHEN** the user sets the `Milk` need's notes to `  2% only  ` and saves
- **THEN** the need's notes are `2% only` and the catalog item's notes are unchanged

### Requirement: Person assignment
A need MAY be assigned to one person in the same home. A new assignment SHALL name an active person; a save MAY keep the need's current person after that person is archived. Assignment SHALL belong to the occurrence: a new occurrence SHALL NOT inherit the earlier assignee.

#### Scenario: Assignment not inherited
- **WHEN** a need assigned to Alex is removed and the same item is added again
- **THEN** the new need has no person

#### Scenario: Archived person kept
- **WHEN** a need is assigned to Alex, Alex is archived, and the user edits the need's quantity and saves
- **THEN** the save succeeds and the need is still assigned to Alex

### Requirement: Need lifecycle
A need SHALL be in exactly one of three states: active, cleared (taken off the list by an undoable clear operation that it names) or archived (off the list with no operation to undo). Only active needs SHALL appear on the list. An older record stored as active but still naming a clear operation SHALL read as active and lose that operation on its next change.

#### Scenario: Cleared need leaves the list
- **WHEN** the user removes `Milk`
- **THEN** the `Milk` need is cleared under the removal's operation and no longer appears on the list

### Requirement: Revisions guard every change
Every edit SHALL require an active need and increase its revision by 1, with the exception below. Clearing SHALL require an active need at the exact revision the caller captured and room for two more increments, so that undo can also advance. A revision that cannot advance SHALL refuse the change. Commands SHALL report a lifecycle or revision mismatch as `scopeChanged` and SHALL write nothing.

#### Scenario: Stale revision
- **WHEN** the user removes a need using revision 4 but another device already advanced it to 5
- **THEN** the remove fails with `scopeChanged` and no clear operation is recorded

#### Scenario: Exhausted revision
- **WHEN** a need's revision is one below the largest 64-bit value and the user removes it
- **THEN** the remove fails and no clear operation is recorded

### Requirement: Category moves keep one-time revisions
A category merge, its undo or a category deletion SHALL change a one-time need's category without changing its revision or lifecycle (household-metadata).

#### Scenario: Category moves keep one-time revisions
- **WHEN** a category merge moves a one-time grocery into another category
- **THEN** the grocery's revision and lifecycle are unchanged

### Requirement: One active remembered need per catalog item
Choosing a catalog item through a suggestion, Add to Groceries or Add to list SHALL reuse the item's active need instead of creating a second one. After that need is removed, adding the item SHALL create a new occurrence with a new UUID and the item's saved purchase rules. An archived catalog item SHALL NOT create new demand. With personal carts set up, a need fulfilled by any shopper's household checkout SHALL NOT count as active for this rule.

#### Scenario: Re-add while active
- **WHEN** `Milk` is already on the list and the user chooses `Milk` in Add item
- **THEN** no new need is created and the existing `Milk` need opens in the editor

#### Scenario: Re-add after removal
- **WHEN** `Milk` was removed and the user adds `Milk` again
- **THEN** a new need with a new UUID appears and an undo of the old removal cannot replace it

### Requirement: Suggestion choice is checked against the current view
Choosing a suggestion SHALL write only when the item's revision is still the one the suggestion showed and the item still belongs to the home, is allowed at the selected store and matches the current store filters, search text and category; otherwise, or when the need the row showed is gone, it SHALL fail with `scopeChanged`.

#### Scenario: Item edited elsewhere
- **WHEN** another device renames or archives `Milk` after the suggestion appeared and the user chooses it
- **THEN** nothing is added and the editor says `The item or household changed. Your draft has been kept; close it and reopen the current item.`

### Requirement: Changed active need is opened, not written
If the item's active need differs from the one the row showed, or one appeared since, the choice SHALL open that need without writing, and the chosen person is not applied. With `Urgent only` on, only an Urgent existing need SHALL be focused and no need SHALL be created.

#### Scenario: Changed active need is opened, not written
- **WHEN** a suggestion showed `Milk` with no need and another device added one before the tap
- **THEN** the existing `Milk` need opens and nothing is written

### Requirement: Create a remembered grocery
Creating a remembered grocery from the editor SHALL create the catalog item and its need in one save, or neither. The catalog item SHALL be `Any store` when no store is chosen. Its name SHALL be trimmed and SHALL NOT be blank.

#### Scenario: Atomic creation
- **WHEN** the save of a new remembered `Oat milk` is refused by the store
- **THEN** neither a catalog item nor a need named `Oat milk` exists, before or after relaunch

### Requirement: Catalog name collisions
When the normalised name of a new catalog item, or the name of an existing one whose normalised form changed (re-casing or re-spacing does not count), matches another catalog item in the home, archived ones included, the save SHALL fail with a name collision. Normalising SHALL fold case, diacritics, character width and runs of whitespace. The user MAY then tap `Create distinct item` (identifier `shopping.grocery.createDistinct`) to save anyway.

#### Scenario: Name collision
- **WHEN** the catalog has `Greek Yogurt` and the user saves a new remembered `greek  yogurt`
- **THEN** nothing is saved and the editor says `A remembered item already has this name. Choose an existing match above or explicitly create a distinct item.`

#### Scenario: Create distinct item
- **WHEN** the collision message is showing and the user taps `Create distinct item`
- **THEN** a second catalog item with the typed name is created together with its need, and `Greek Yogurt` is unchanged

### Requirement: Create a one-time grocery
Adding a one-time grocery SHALL trim its title and reject a blank title with `invalidName`. Its stores SHALL belong to the home, with at least one active store unless `Any store` is set or no store is chosen. Its category and person SHALL be active. The one-time `Any store` flag SHALL be stored as chosen.

#### Scenario: Blank title
- **WHEN** the user enters a one-time grocery named `"   "`
- **THEN** Save is disabled, and a command given that title fails with `invalidName`

#### Scenario: Category archived meanwhile
- **WHEN** the chosen category is archived before the user saves a new one-time grocery
- **THEN** nothing is saved and the editor says `This category is unavailable. Choose another category or Uncategorized.`

### Requirement: Save a remembered need atomically
Saving a remembered need SHALL update the catalog item (name, item notes, category, purchase rules) and the need (title, quantity, purchase notes, urgency, person) in one save, increasing both revisions, or change neither. The need SHALL be its item's only active need. An archived category SHALL be accepted only when it is the item's current category. The catalog item need not be active.

#### Scenario: Denied composite save
- **WHEN** a remembered save fails because the chosen category was archived meanwhile
- **THEN** neither the catalog item nor the need changes

#### Scenario: Purchase rules of another home
- **WHEN** a save names a store that belongs to another home
- **THEN** the save fails with `scopeChanged` and nothing changes

### Requirement: Save a one-time need
Saving a one-time need SHALL change only the need: title, category, stores, `Any store`, quantity, notes, urgency and person. The same title, store, category and person rules as creation SHALL apply, except that the need's current category and person MAY be kept after they are archived.

#### Scenario: One-time edit
- **WHEN** the user renames one-time `Candles` to `Birthday candles` and saves
- **THEN** the need's title changes and no catalog item is created

### Requirement: Start remembering a one-time need
The editor of an existing one-time need SHALL offer `Remember this item` (identifier `shopping.grocery.promotion.start`), which reveals a `Remember this item` section with `Create new` and `Use existing` and changes the Save button to `Remember`. Nothing SHALL change until the user taps `Remember`. `Keep as one-time` (identifier `shopping.grocery.promotion.keepOneTime`) SHALL leave this mode.

#### Scenario: Cancel promotion
- **WHEN** the user taps `Remember this item`, then `Keep as one-time`, then cancels the editor
- **THEN** the need is still one-time and no catalog item was created

### Requirement: Remember as a new catalog item
`Create new` SHALL create a catalog item from the edited name, item notes, category and purchase rules, subject to the name-collision rule, and link the same need to it in one save. It SHALL accept the need's current category even when archived, and SHALL refuse any other archived category with `categoryNotFound`. The need SHALL keep its UUID, SHALL lose its own category and stores, and SHALL keep the edited quantity, notes, urgency and person.

#### Scenario: Create new
- **WHEN** the user remembers one-time `Birthday candles` with `Create new`
- **THEN** a catalog item is created from the edited name, category, purchase rules and item notes, and the same need becomes remembered with its quantity, notes and urgency kept

#### Scenario: Current category archived
- **WHEN** the one-time need's category `Party` is archived and the user remembers it with `Create new`
- **THEN** the new catalog item is in `Party` and the need becomes remembered

#### Scenario: Another archived category
- **WHEN** the request names an archived category other than the need's own
- **THEN** nothing changes and the editor says `This category is unavailable. Choose another category or Uncategorized.`

#### Scenario: Collision during Create new
- **WHEN** the user chooses `Create new` for `milk` and the catalog already has `Milk`
- **THEN** the editor shows the collision message with `Use existing Milk` and `Create distinct item`

### Requirement: Remember as an existing catalog item
`Use existing` SHALL link the need to the chosen active catalog item without changing that item, keeping the need's UUID and its edited quantity, notes, urgency and person. When the chosen item already has an active need, it SHALL fail with an active-need conflict, keep both needs unchanged and offer `View existing item`. An archived item SHALL fail with `itemArchived`.

#### Scenario: Use existing with active demand
- **WHEN** the user remembers one-time `milk` as the existing `Milk`, which is already on the list
- **THEN** nothing changes and the editor says `That Catalog item is already on the current list. Both items were kept; you can view the existing item or choose another Catalog item.`

#### Scenario: Archived item
- **WHEN** the chosen catalog item is archived before the user taps `Remember`
- **THEN** nothing changes and the editor says `This item is archived in Catalog. Restore it there before adding it again.`

### Requirement: Remove with recovery
Removing a need from its row, its editor (`Remove item`) or Catalog SHALL clear it without confirmation under a new clear operation that records the captured revision and appears in Recently cleared. Removing SHALL NOT delete catalog data. The clear operation SHALL survive relaunch.

#### Scenario: Remove keeps catalog
- **WHEN** the user removes the `Milk` need
- **THEN** `Milk` leaves the list and stays in Catalog

#### Scenario: Remove from Groceries offers Undo
- **WHEN** the user removes `Milk` from its editor
- **THEN** a toast says `Item removed` with `Undo` (identifier `shopping.grocery.undoRemove`)

### Requirement: Where a removal is restored
Once personal carts are set up, it is restored from `Recently cleared` through `Earlier cleared groceries` (purchase-history). Removal SHALL fail with `scopeChanged` when the need is no longer active in the selected home's list.

#### Scenario: Where a removal is restored
- **WHEN** personal carts are set up and the user removes `Milk`
- **THEN** `Milk` can be restored from `Recently cleared` through `Earlier cleared groceries`

### Requirement: Undo restores only untouched needs
Undoing a clear operation SHALL restore a captured need only when that operation cleared it, its revision is still the captured revision + 1, it is still in the operation's home and list, and, for a remembered need, no other active need for the same item exists. Restoring SHALL increase the revision by 1 again. Undo SHALL return the number restored and SHALL skip the others silently.

#### Scenario: Undo after re-add
- **WHEN** the user removes `Milk` from Catalog, adds `Milk` again, then taps Undo
- **THEN** nothing is restored, only the newer `Milk` need is active, and Catalog says `The grocery changed after removal and could not be restored. Review the current list.`

#### Scenario: Undo after relaunch
- **WHEN** the user removes a one-time grocery, quits the app, relaunches and restores it from Recently cleared
- **THEN** the same one-time grocery returns with its title, category, stores, quantity and notes, and the toast says `Restored 1 item`

### Requirement: Undo refuses the wrong scope
Undo SHALL fail with `scopeChanged` when the operation belongs to another home or list than the selected one. It SHALL fail with `incompleteRecoveryData` and change nothing when the operation's snapshot is missing, and with the system's decoding error, changing nothing, when the snapshot cannot be read. It SHALL restore nothing when the operation does not exist.

#### Scenario: Undo for another list
- **WHEN** an Undo command runs for an operation whose home or list is not the selected one (the toast itself is discarded on a home switch, see grocery-list)
- **THEN** nothing is restored and the Groceries screen says `Return to the household where you removed the item to undo it.`

### Requirement: Demand evidence is recorded with each change
With personal carts set up, a save SHALL write a household demand record for each need it inserts and each need whose revision, quantity, notes, urgency, archived state, title, kind, item, list, one-time `Any store`, one-time stores or person changed, except in a save that deletes a home. Before personal carts are set up, no demand record SHALL be written.

#### Scenario: Quantity change
- **WHEN** the user changes a need's quantity from 2 to 3
- **THEN** the same save writes a demand record carrying the need's values

#### Scenario: Before personal carts
- **WHEN** personal carts are not set up and the user changes a quantity
- **THEN** no demand record is written

### Requirement: Category moves record no demand
A category merge, its undo or a category deletion that changes only a one-time need's category SHALL NOT write a demand record; an editor save that changes it SHALL, because it advances the revision.

#### Scenario: Category moves record no demand
- **WHEN** a category merge changes only a one-time need's category
- **THEN** no demand record is written for it

### Requirement: Rule changes and re-adds record demand
With personal carts set up, a real change to a catalog item's `Any store` flag or stores, or to a store's archived state, SHALL write demand records for the affected active needs in the same save; reassigning an equal value SHALL NOT. A new need for a catalog item SHALL record which earlier archived, cleared or fulfilled needs for the same item and list it replaces.

#### Scenario: Store archived
- **WHEN** Costco is archived and `Paper towels` may only be bought at Costco
- **THEN** the same save writes a demand record for the active `Paper towels` need

#### Scenario: Restored after being replaced
- **WHEN** with personal carts set up the user removes `Milk` (A), adds `Milk` (B), removes B, then restores A from Recently cleared
- **THEN** A is not restored and the toast reads `Nothing restored. These groceries were already restored or have newer changes.`

#### Scenario: Replacement after checkout
- **WHEN** `Milk` was checked out and the user adds `Milk` again
- **THEN** the new need's demand record names the checked-out `Milk` need as replaced

### Requirement: Replaced needs count as fulfilled
A replaced need SHALL count as fulfilled. Restoring a removal or clear SHALL skip a need that counts as fulfilled, so it is reported as skipped, never as restored while staying hidden.

#### Scenario: Replaced needs count as fulfilled
- **WHEN** a need was replaced by a newer occurrence
- **THEN** the replaced need counts as fulfilled

#### Scenario: Restore skips a replaced need
- **WHEN** the removal of a replaced need is undone
- **THEN** the restore count does not include it and the need stays removed

### Requirement: Command errors read as plain language
Every `NeedServiceError` and `PersistencePermissionError` SHALL describe itself in a plain sentence, so an alert that shows an error's description never shows a type name or error number. A refused insert, update or delete SHALL read `You can’t change this home. Ask the owner for editing access.`

#### Scenario: Duplicate record in an alert
- **WHEN** a Groceries command fails with `invalidOccurrenceIdentity`
- **THEN** the alert reads `This grocery has conflicting saved copies. Nothing was changed.`

#### Scenario: Read-only home
- **WHEN** a write is refused by the home's permissions
- **THEN** the alert reads `You can’t change this home. Ask the owner for editing access.`
