# household-metadata Specification

## Purpose

Covers the stores, categories and people that belong to a home: naming, ordering, archive and restore, delete-or-archive rules, deleting and merging categories with undo, the management screens, selection mode and batch actions.

## Requirements

### Requirement: Stores, categories and people belong to one home
Each store, category and person SHALL have a stable UUID, a name, a display order, an archived flag and a revision, and SHALL belong to one household in one persistent store. Every management command SHALL name the household, and where it applies the list, it acts on, and SHALL fail with `scopeChanged` and change nothing when the list or target record belongs elsewhere. No relationship from these records SHALL cascade a deletion into catalog items or groceries.

#### Scenario: Record from another home
- **WHEN** a rename names a store that belongs to a different persistent store
- **THEN** the command fails with `scopeChanged` and neither store changes

### Requirement: Invalid identities are rejected
A store, category or person with a zero UUID, or with a UUID shared by more than one imported record, SHALL be rejected as an invalid identity and SHALL NOT be shown on management screens.

#### Scenario: Imported duplicate identity
- **WHEN** two imported stores share one UUID and the user reorders stores
- **THEN** the reorder is rejected and no display order changes

### Requirement: Names are trimmed and never merged
Create and rename SHALL trim leading and trailing whitespace and newlines, and SHALL reject a name that is empty after trimming with `invalidName`. Names SHALL NOT be unique: two stores, categories or people MAY share a name, and the app SHALL NOT merge them. Rename SHALL change only the name of the same record and SHALL work on archived records.

#### Scenario: Trimmed rename
- **WHEN** the user renames a store to `"  Costco \n"`
- **THEN** the store is named `Costco` and keeps its UUID and purchase rules

#### Scenario: Blank rename
- **WHEN** the user renames a store to `" \n "`
- **THEN** the command fails with `invalidName` and the old name stays

### Requirement: Display order
Management screens, filters and pickers SHALL list records by display order ascending, breaking ties by UUID string ascending. A new store or person SHALL be placed after the last active record (highest active display order + 1, or 0 when none is active). A new category SHALL be placed after every category, archived ones included. There SHALL be no starter stores, categories or people in a new home.

#### Scenario: New store goes last
- **WHEN** a home has active stores at orders 0, 1 and 2 and the user adds `Aldi`
- **THEN** `Aldi` gets order 3 and appears last in Stores

### Requirement: Reorder the active records
Reorder SHALL take the complete ordered list of active record IDs for the home and assign positions 0 to n−1. The command SHALL fail with `scopeChanged` and change nothing if the list omits an active record, repeats one, or names an archived, foreign, zero or unknown ID. Only records whose position changes SHALL get a new order and a revision increase. Archived records SHALL keep their order and SHALL NOT be draggable. The order SHALL survive relaunch.

#### Scenario: Partial reorder rejected
- **WHEN** a home has active stores A, B and C and a reorder names only C and A
- **THEN** the reorder fails and the order stays A, B, C

### Requirement: Revisions guard concurrent edits
Each change to a store, category or person (rename, archive, restore, an actual reorder, or a category merge undo) SHALL increase its revision by 1. Archiving an archived record or restoring an active one SHALL report `unchanged` and SHALL NOT increase the revision. Batch and merge commands SHALL use the revision captured at preview time to skip records changed since.

#### Scenario: Repeated archive
- **WHEN** the user archives a store that is already archived
- **THEN** the result is `unchanged` and its revision does not change

### Requirement: Archive and restore keep every link
Archive SHALL set the archived flag and keep every catalog item, one-time grocery and grocery assignment that refers to the record. Restore SHALL clear the flag and place the record after the last active record, not at its old position. Single archive and restore SHALL run without confirmation.

#### Scenario: Restore goes last
- **WHEN** stores are ordered Third, First, Second and the user archives First and then restores it
- **THEN** the active order is Third, Second, First

### Requirement: Archived stores are not shopping destinations
Only active stores SHALL count toward where an item can be bought. An item restricted only to archived stores SHALL have no active destination and SHALL NOT become `Any store`. Restoring the store SHALL bring the saved restriction back without recreating it. An archived store SHALL NOT be offered as a new purchase-rule choice, except that an editor MAY keep one already on the item when the item is `Any store` or also names an active store.

#### Scenario: Only store archived
- **WHEN** an item may only be bought at Costco and the user archives Costco
- **THEN** the item is available at no store, keeps its Costco restriction, and is available at Costco again after Costco is restored

### Requirement: Archived categories and people are not newly assignable
An archived category SHALL NOT be assigned to a catalog item or one-time grocery that does not already use it; an edit that keeps the item's existing archived category SHALL succeed. An archived person SHALL NOT be newly assigned to a grocery; a grocery already assigned to that person SHALL keep the assignment. Person assignment SHALL belong to one grocery occurrence.

#### Scenario: Archived category kept on edit
- **WHEN** a catalog item uses the archived category `Bakery` and the user edits its notes
- **THEN** the save succeeds and the item still uses `Bakery`

#### Scenario: Archived category for new data
- **WHEN** the user tries to assign archived `Bakery` to another item
- **THEN** the command fails with `categoryNotFound`

### Requirement: Delete a store or person only when unused
Delete SHALL permanently remove a store only when no catalog item and no one-time grocery refers to it, and a person only when no grocery is assigned to them; archived items and cleared or archived groceries SHALL count. A referenced record SHALL be archived instead. The app SHALL preview which will happen. A previewed archive SHALL never become a permanent delete, even if the references have gone.

#### Scenario: Unused store
- **WHEN** the user deletes a store that nothing refers to
- **THEN** the alert reads `Delete <name>?` with `This store has no catalog or one-time grocery references and will be removed.` and, after `Delete store`, the store is gone

#### Scenario: Store in use
- **WHEN** the user deletes a store that a catalog item is restricted to
- **THEN** the alert is titled `Can’t delete <name>` and offers `Archive store` and `Cancel`

#### Scenario: Reference appears after preview
- **WHEN** the user confirms `Delete store` but a grocery started using the store after the preview
- **THEN** the store is archived and an alert titled `Store archived` says `A saved item or grocery began using <name>, so it was archived instead of permanently deleted.`

#### Scenario: Person with assignments
- **WHEN** the user deletes a person assigned to groceries
- **THEN** the dialog is titled `Archive <name>?`, says `This person is assigned to groceries, so archiving keeps those assignments visible and recoverable.`, and offers `Archive person`

### Requirement: Delete a category by moving its items
Deleting a category SHALL never delete items or groceries. A category with no catalog items and no one-time groceries, archived ones included, SHALL be deleted at once without confirmation. For a category in use, the user SHALL choose another category or `Uncategorized`, and every catalog item and one-time grocery, cleared ones included, SHALL move there before the category is deleted. The move SHALL change nothing if the category or its references changed since the menu was built.

#### Scenario: Unused category
- **WHEN** the user deletes the unused category `Snacks`
- **THEN** it is removed and a toast reads `Snacks deleted` with `Undo`

#### Scenario: Category in use
- **WHEN** the user deletes `Drinks`, which has two items, and chooses `Uncategorized` under `Move items to`
- **THEN** both items become uncategorized, `Drinks` is removed, and a toast reads `Drinks deleted; items moved to Uncategorized` with `Undo`

#### Scenario: Category gained items
- **WHEN** an unused category gains an item between showing the row and the delete
- **THEN** nothing is deleted and a notice reads `<name> now has items. Delete again to choose where to move them.`

### Requirement: Merge categories
`Merge Into` SHALL offer every other category of the home (archived ones labelled `<name> (Archived)`) when the home has more than one category, and SHALL move the source's items and one-time groceries into the chosen category, then delete the source. Moving a one-time grocery's category SHALL NOT increase that grocery's revision, so an earlier captured clear still applies.

#### Scenario: Merge
- **WHEN** the user merges `Soda` into `Drinks`
- **THEN** Soda's items move to Drinks and a toast reads `Soda merged into Drinks` with `Undo`

### Requirement: Undo a category delete or merge
For 10 seconds, and only while the same home is selected, the delete or merge toast SHALL offer `Undo`. Undo SHALL recreate the category with the same UUID, name, archived flag and display order, shifting later categories down by one if that position is now taken. It SHALL move back only the items and one-time groceries that are still in the destination and unchanged since the move.

#### Scenario: Newer edit kept
- **WHEN** the user merges `Soda` into `Drinks`, then edits one moved item, then taps Undo
- **THEN** `Soda` returns with its other items, the edited item stays in `Drinks`, and the notice reads `Category restored. Some newer item changes were kept.`

#### Scenario: Position restored
- **WHEN** categories are Bakery 0, Drinks 1, Produce 2, the user deletes the unused Drinks, reorders to Produce, Bakery, then taps Undo
- **THEN** the order is Produce, Drinks, Bakery

#### Scenario: Category already exists
- **WHEN** a category with the same UUID already exists at Undo time
- **THEN** Undo fails with `Couldn’t undo. A newer category change was kept.`

### Requirement: Management screens
The `Stores`, `Categories` and `People` screens SHALL list active records in display order, then an `Archived` section whose rows show `Archived`. Tapping a row SHALL open rename. Each row SHALL offer trailing swipe actions Archive or Restore, and Delete; the same actions and `Select` SHALL be in its context menu, and as named accessibility actions.

#### Scenario: Archived section
- **WHEN** a home has active Costco and archived Publix
- **THEN** Stores lists Costco, then an Archived section with Publix marked Archived

### Requirement: Name editor sheet
Adding or renaming SHALL use a sheet titled `Add store`, `Rename store`, `Add category`, `Rename category`, `Add person` or `Rename person`, with one name field. Save SHALL be disabled while the trimmed name is empty or a save is running. The field SHALL take focus only when adding. The draft SHALL be kept per home if the sheet closes before saving.

#### Scenario: Record deleted while renaming
- **WHEN** another device deletes a person while their rename sheet is open
- **THEN** the sheet says `This person is no longer available. Your draft is still here.` and Save is disabled

#### Scenario: Home unavailable while adding
- **WHEN** the home becomes unavailable while the Add store sheet is open
- **THEN** the sheet says `This household is unavailable. Your draft is still here.` and Save is disabled

#### Scenario: Save fails
- **WHEN** saving a category fails
- **THEN** an alert titled `Couldn’t update categories` appears and the draft stays

### Requirement: Selection mode
Each management screen SHALL have `Select` and an add button. In selection mode the title SHALL read `<n> Selected`, `Done` SHALL leave selection mode, and `Select All` / `Deselect All` SHALL toggle every visible record. A bottom bar SHALL offer Delete, Archive (enabled when a selected record is active), Restore (enabled when one is archived) and Edit (only when exactly one is selected). The selection SHALL clear when the home changes.

#### Scenario: Categories batch
- **WHEN** two categories are selected
- **THEN** Delete and `Merge Into` are disabled until exactly one is selected

#### Scenario: Selection cleared on home change
- **WHEN** the user switches home while stores are selected
- **THEN** the selection is cleared

### Requirement: Batch actions
A batch SHALL capture each record's revision, then apply only to records unchanged since, counting changed and missing records as skipped. Batch Archive and Restore SHALL apply at once; batch Delete SHALL first confirm with a summary.

#### Scenario: Delete summary
- **WHEN** the user selects three stores, two unused and one in use, and taps Delete
- **THEN** the dialog says `2 will be permanently deleted. 1 will be archived. Changes made after this review will be skipped.`

#### Scenario: Mixed batch delete
- **WHEN** the user selects an unused store and a store in use, taps Delete and confirms
- **THEN** the unused store is deleted, the used store is archived, and the result reads `Deleted 1. Archived 1 still in use instead of deleting.`

### Requirement: Add a store or category from an editor
Item and grocery editors SHALL offer `Add store` and `Add category` sheets that return the new record to the editor. Saving SHALL always create a new store or category, even when the name matches an existing one. The `Add store` footer SHALL read `Save store adds it to your household. The item is saved separately.`

#### Scenario: Reuse an archived store
- **WHEN** the user types `cost` in Add store and chooses `Restore and use Costco` under `Existing stores`
- **THEN** Costco is restored, placed last among active stores, and selected in the editor
