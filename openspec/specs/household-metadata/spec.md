# household-metadata Specification

## Purpose

Covers the rules for the stores, categories and people that belong to a home: naming, ordering, archive and restore, delete-or-archive rules, and deleting and merging categories with undo. The screens that run these commands are in `metadata-management`.

## Requirements

### Requirement: Stores, categories and people belong to one home
Each store, category and person SHALL have a stable UUID, a name, a display order, an archived flag and a revision, and SHALL belong to one household in one persistent store. Every management command SHALL name the household, and where it applies the list, it acts on. A command SHALL change nothing and fail with `scopeChanged` when the list or target record belongs elsewhere. No relationship from these records SHALL cascade a deletion into catalog items or groceries.

#### Scenario: Record from another home
- **WHEN** a rename names a store that belongs to a different persistent store
- **THEN** the command fails with `scopeChanged` and neither store changes

#### Scenario: Conflicting imported list
- **WHEN** an imported record duplicates the home's grocery list UUID after a management screen was drawn, and the user saves a change
- **THEN** the command is rejected and nothing changes

### Requirement: Invalid identities are rejected
A store, category or person with a zero UUID, or with a UUID shared by more than one record, SHALL NOT be shown on management screens, and commands that touch it SHALL change nothing.

#### Scenario: Imported duplicate identity
- **WHEN** two imported stores share one UUID and the user reorders stores
- **THEN** the reorder is rejected and no display order changes

### Requirement: Names are trimmed and never merged
Create and rename SHALL trim leading and trailing whitespace and newlines, and SHALL reject a name that is empty after trimming with `invalidName`. Names SHALL NOT be unique: two stores, categories or people MAY share a name, and the app SHALL NOT merge them.

#### Scenario: Trimmed rename
- **WHEN** the user renames a store to `"  Costco \n"`
- **THEN** the store is named `Costco` and keeps its UUID and purchase rules

#### Scenario: Blank rename
- **WHEN** a rename passes `" \n "` as the name
- **THEN** the command fails with `invalidName` and the old name stays

### Requirement: Category suggestion Create reuses a name
The one exception is a category suggestion's `Create`, which reuses a single active category with the same normalised name and fails when two match (category-intelligence). Rename SHALL change only the name of the same record and SHALL work on archived records.

#### Scenario: Category suggestion Create reuses a name
- **WHEN** an active category `Bakery` exists and a category suggestion's `Create` proposes `bakery`
- **THEN** the existing `Bakery` is used and no category is created

### Requirement: Display order
Management screens, filters and pickers SHALL list records by display order ascending, breaking ties by UUID ascending. A new store or person SHALL be placed after the last active record: the highest active display order plus 1, or 0 when none is active. A new category SHALL be placed after every category, archived ones included. A new home SHALL have no stores, categories or people.

#### Scenario: New store goes last
- **WHEN** a home has active stores at orders 0, 1 and 2 and the user adds `Aldi`
- **THEN** `Aldi` gets order 3 and appears last in Stores

### Requirement: Reorder the active records
The user SHALL be able to drag active records into a new order on their management screen. Reorder SHALL assign positions 0 to n−1 and change only records whose position differs. Archived records SHALL keep their order and SHALL NOT be draggable. The order SHALL survive relaunch.

#### Scenario: Order kept after relaunch
- **WHEN** the user drags Publix above Costco and relaunches the app
- **THEN** Stores lists Publix above Costco

### Requirement: Reorder needs the complete active set
Reorder SHALL take the complete ordered list of active record IDs for the home. It SHALL fail with `scopeChanged` and change nothing if the list omits an active record, repeats one, or names an archived, foreign, zero or unknown ID.

#### Scenario: Partial reorder rejected
- **WHEN** a home has active stores A, B and C and a reorder names only C and A
- **THEN** the reorder fails and the order stays A, B, C

### Requirement: Revisions guard concurrent edits
Each change to a store, category or person (rename, archive, restore, an actual reorder, or a category merge undo) SHALL increase its revision. Archiving an archived record or restoring an active one SHALL report `unchanged` and SHALL NOT increase the revision. Batch and category merge commands SHALL compare the revision they captured before writing, so a record changed in between is not overwritten.

#### Scenario: Repeated archive
- **WHEN** the user archives a store that is already archived
- **THEN** the result is `unchanged` and its revision does not change

### Requirement: Archive and restore keep every link
Archive SHALL set the archived flag and keep every catalog item, one-time grocery and grocery assignment that refers to the record. Restore SHALL clear the flag and place the record after the last active record, not at its old position. Single archive and restore SHALL run without confirmation.

#### Scenario: Restore goes last
- **WHEN** stores are ordered Third, First, Second and the user archives First and then restores it
- **THEN** the active order is Third, Second, First

### Requirement: Archived stores are not shopping destinations
Only active stores SHALL count toward where an item can be bought (see `store-eligibility`). An item restricted only to archived stores SHALL have no active destination and SHALL NOT become `Any store`. Restoring the store SHALL bring the saved restriction back without recreating it. The purchase-rule picker is specified in store-eligibility.

#### Scenario: Only store archived
- **WHEN** an item may only be bought at Costco and the user archives Costco
- **THEN** the item is available at no store, keeps its Costco restriction, and is available at Costco again after Costco is restored

### Requirement: Archived categories and people are not newly assignable
An archived category SHALL NOT be assigned to a catalog item or one-time grocery that does not already use it; an edit that keeps the existing archived category SHALL succeed. The exception is merging a category, or deleting it by moving its items, into an archived category, which moves those items into it. An archived person SHALL NOT be newly assigned to a grocery; a grocery already assigned to that person SHALL keep the assignment. Person assignment SHALL belong to one grocery occurrence.

#### Scenario: Archived category kept on edit
- **WHEN** a catalog item uses the archived category `Bakery` and the user edits its notes
- **THEN** the save succeeds and the item still uses `Bakery`

#### Scenario: Archived category for new data
- **WHEN** a command assigns archived `Bakery` to another item
- **THEN** the command fails with `categoryNotFound`

### Requirement: Delete a store or person only when unused
Delete SHALL permanently remove a store only when no catalog item and no one-time grocery refers to it, and a person only when no grocery is assigned to them. Archived items and cleared groceries SHALL count as references. A referenced record SHALL be archived instead. The app SHALL show which will happen before it acts. A confirmed archive SHALL never become a permanent delete, even if the references have gone.

#### Scenario: Unused store
- **WHEN** the user deletes a store that nothing refers to
- **THEN** an alert titled `Delete <name>?` says `This store has no catalog or one-time grocery references and will be removed.` and, after `Delete store`, the store is gone

#### Scenario: Store in use
- **WHEN** the user deletes a store that a catalog item is restricted to
- **THEN** an alert titled `Archive <name>?` says `This store is still used by saved items or groceries, so it cannot be permanently deleted. You can archive it instead and keep those purchase rules recoverable.` and offers `Archive store`, which is not styled as destructive, and `Cancel`

#### Scenario: Reference appears before a store delete is confirmed
- **WHEN** a grocery starts using the store after the alert appeared and the user taps `Delete store`
- **THEN** the store is archived and an alert titled `Store archived` says `A saved item or grocery began using <name>, so it was archived instead of permanently deleted.`

#### Scenario: Unused person
- **WHEN** the user deletes a person assigned to no groceries
- **THEN** a dialog titled `Delete <name>?` says `This person is not assigned to any groceries and can be deleted.` and offers `Delete person` and `Cancel`

#### Scenario: Person with assignments
- **WHEN** the user deletes a person assigned to groceries
- **THEN** a dialog titled `Archive <name>?` says `This person is assigned to groceries, so archiving keeps those assignments visible and recoverable.` and offers `Archive person`, which is not styled as destructive, and `Cancel`

#### Scenario: Assignment appears before a person delete is confirmed
- **WHEN** a grocery is assigned to the person after the dialog appeared and the user taps `Delete person`
- **THEN** the person is archived and an alert titled `Person archived` says `A grocery was assigned to <name>, so they were archived instead of permanently deleted.`

#### Scenario: Delete an archived person who is still assigned
- **WHEN** the user deletes an archived person who is assigned to groceries
- **THEN** a dialog titled `Can’t delete <name>` says `Groceries are still assigned to this archived person, so they must stay archived to keep those assignments visible.` and offers only `OK`, and the person is unchanged

#### Scenario: Delete an archived store that is still in use
- **WHEN** the user deletes an archived store that a catalog item refers to
- **THEN** an alert titled `Can’t delete <name>` says `Saved items or groceries still use this archived store, so it must stay archived to keep their purchase rules recoverable.` and offers only `OK`, and the store's revision does not change

### Requirement: Delete a category by moving its items
Deleting a category SHALL never delete items or groceries. For a category in use, Delete SHALL open a menu with every other category under `Move items to`, then `Uncategorized` (identifier `shopping.categories.deleteUncategorized`). Every catalog item and one-time grocery of the category, cleared ones included, SHALL move to the chosen destination before the category is deleted.

#### Scenario: Category in use
- **WHEN** the user deletes `Drinks`, which has two items, and chooses `Uncategorized`
- **THEN** both items become uncategorized, `Drinks` is removed, and a toast reads `Drinks deleted; items moved to Uncategorized` with `Undo`

### Requirement: Delete an unused category
A category with no catalog items and no one-time groceries, archived ones included, SHALL be deleted at once without confirmation, with a `<name> deleted` toast that offers `Undo`. The delete SHALL change nothing if the category or its references changed after the app read them.

#### Scenario: Unused category
- **WHEN** the user deletes the unused category `Snacks`
- **THEN** it is removed and a toast reads `Snacks deleted` with `Undo`

#### Scenario: Unused category gained items
- **WHEN** the user taps Delete on a category shown as unused, and the app finds that it now has items
- **THEN** nothing is deleted and a notice toast reads `<name> now has items. Delete again to choose where to move them.`

#### Scenario: Unused category changed during the delete
- **WHEN** an unused category changes between the app reading it and deleting it
- **THEN** nothing is deleted and a notice toast reads `Category changed. Delete again to choose what happens to its items.`

### Requirement: Merge categories
When the home has more than one category, `Merge Into` SHALL offer every other category, with archived ones labelled `<name> (Archived)`. Choosing one SHALL move the source's items and one-time groceries into it and delete the source, without confirmation. A write SHALL change nothing (`scopeChanged`) if the source's revision, name, display order, archived flag, references or set of archived one-time groceries changed after the app read them, or if any reference is at the maximum revision.

#### Scenario: Merge
- **WHEN** the user merges `Soda`, which has items, into `Drinks`
- **THEN** Soda's items move to Drinks, Soda is removed, and a toast reads `Soda merged into Drinks` with `Undo`

### Requirement: Merge feedback and grocery revisions
The merge toast SHALL read `<source> merged into <destination>`, or `<source> deleted` when the source had no references, and SHALL offer `Undo`. Moving a one-time grocery's category SHALL NOT increase that grocery's revision, so an earlier captured clear still applies. Each moved catalog item's revision SHALL increase, on the merge and again on its undo, so earlier captured catalog actions and suggestions for those items are skipped as changed.

#### Scenario: Merge an empty category
- **WHEN** the user merges the unused `Soda` into `Drinks`
- **THEN** Soda is removed and the toast reads `Soda deleted`

#### Scenario: Earlier clear still applies
- **WHEN** a one-time grocery is captured for clearing and its category is then merged
- **THEN** the captured clear still clears it

### Requirement: Undo a category delete or merge
The delete or merge toast SHALL offer `Undo` (identifier `shopping.categories.undoDelete`) for as long as app-shell keeps an action toast, while the same home stays open. Undo SHALL recreate the category with the same UUID, name, archived flag and display order. Undo SHALL move back only the items and one-time groceries that are still in the destination and unchanged since the move.

#### Scenario: Newer edit kept
- **WHEN** the user merges `Soda` into `Drinks`, then edits one moved item, then taps `Undo`
- **THEN** `Soda` returns with its other items, the edited item stays in `Drinks`, and a notice toast reads `Category restored. Some newer item changes were kept.`

#### Scenario: Position restored
- **WHEN** categories are Bakery 0, Drinks 1, Produce 2, the user deletes the unused Drinks, reorders to Produce, Bakery, then taps `Undo`
- **THEN** the order is Produce, Drinks, Bakery

#### Scenario: Destination deleted before Undo
- **WHEN** the user merges `Soda` into `Drinks`, deletes `Drinks`, then taps `Undo`
- **THEN** `Soda` is recreated, every reference counts as changed, and the toast reads `Category restored. Some newer item changes were kept.`

#### Scenario: Category already exists
- **WHEN** a category with the same UUID already exists at Undo time
- **THEN** nothing changes and a failure toast reads `Couldn’t undo. A newer category change was kept.`

### Requirement: Undo restores the position
If another category of the same archived state now holds that position, it and every later one SHALL move down by one.

#### Scenario: Undo restores the position
- **WHEN** another category now holds the restored category's position
- **THEN** it and every later category move down by one

### Requirement: Category Undo waits for the restore
The delete or merge toast SHALL stay, ignoring further taps on `Undo`, until the restore returns. It SHALL close once the restore returns, including when the undo is refused because a newer change was kept. If the restore throws, the toast SHALL stay so `Undo` can be tried again, and while Categories is open the error SHALL show.

#### Scenario: Undo failure keeps the toast
- **WHEN** the user taps `Undo` while Categories is open and the restore throws
- **THEN** the error shows and the delete or merge toast with `Undo` stays

#### Scenario: Refused undo closes the toast
- **WHEN** a category with the same UUID already exists and the user taps `Undo`
- **THEN** the `Undo` toast closes and a failure toast reads `Couldn’t undo. A newer category change was kept.`
