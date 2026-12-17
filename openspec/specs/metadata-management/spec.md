# metadata-management Specification

## Purpose

Covers the screens and sheets that manage a home's stores, categories and people: the lists, row actions, name editors and their drafts, selection mode, batch actions, and adding a store or category from an editor. The data rules behind them are in `household-metadata`.

## Requirements

### Requirement: Management screens
The `Stores`, `Categories` and `People` screens SHALL list only the current home's records, and none while the home's grocery list is unreadable: active ones in display order, then, when any exist, an `Archived` section whose rows show `Archived`. Tapping a row outside selection mode SHALL open rename.

#### Scenario: Archived section
- **WHEN** a home has active Costco and archived Publix
- **THEN** Stores lists Costco, then an `Archived` section with Publix marked `Archived`

#### Scenario: Empty screen
- **WHEN** a home has no people
- **THEN** People shows an empty list, `Select` is disabled and the add button is enabled

#### Scenario: Unreadable home
- **WHEN** the home's grocery list becomes unreadable while People is open
- **THEN** People lists no rows and Add and Select are disabled

### Requirement: Row actions
Each row SHALL offer trailing swipe actions Archive or Restore, and Delete, with no full swipe, disabled while the home is unreadable. Its context menu SHALL offer `Select`, Archive or Restore, and Delete; category rows SHALL also offer `Merge Into`. A row action SHALL do nothing when the home is unreadable or the record is no longer listed. Identifiers SHALL be `shopping.<stores|categories|people>.archive.<UUID>`, `.delete.<UUID>` and, for the context `Select`, `.contextSelect.<UUID>`.

#### Scenario: Swipe an archived store
- **WHEN** the user swipes an archived store row
- **THEN** the actions are Restore and Delete

#### Scenario: Stale person row
- **WHEN** the home becomes unreadable while a person's swipe actions are showing
- **THEN** Archive and Delete are disabled and nothing is written

### Requirement: Row accessibility actions
Each management row SHALL offer named accessibility actions `Edit <name>` and `Archive <name>` or `Restore <name>`. Store and person rows SHALL also offer `Delete <name>`. Category rows SHALL offer `Merge into <other>` for every other category (`Merge into <other>, Archived` for an archived one), then `Move items to Uncategorized and delete <name>` when the category is in use, or `Delete <name>` when it is not.

#### Scenario: Category in use with VoiceOver
- **WHEN** a VoiceOver user lists actions for `Produce`, which has items
- **THEN** the actions include `Move items to Uncategorized and delete Produce` and no `Delete Produce`

### Requirement: Name editor sheet
Adding or renaming SHALL use a sheet titled `Add store`, `Rename store`, `Add category`, `Rename category`, `Add person` or `Rename person`, with one field titled `Store name`, `Category name` or `Person name`, `Cancel`, and a checkmark labelled `Save store`, `Save category` or `Save person`. Field identifiers SHALL be `shopping.stores.name`, `shopping.categories.name` and `shopping.people.name`. The field SHALL take focus only when adding.

#### Scenario: Save fails
- **WHEN** saving a category fails
- **THEN** the draft stays and the sheet shows the error's description in red

### Requirement: Name editor enablement
Save, including the keyboard's Done key, SHALL work only when the trimmed name is not empty, the target is available and no save is running. While saving, the field and `Cancel` SHALL be disabled and the sheet SHALL NOT be swiped away.

#### Scenario: Record deleted while renaming
- **WHEN** another device deletes a person while their rename sheet is open
- **THEN** the sheet says `This person is no longer available. Your draft is still here.` and Save is disabled

#### Scenario: Home unreadable while adding
- **WHEN** the home's grocery list stops being readable while the `Add store` sheet is open
- **THEN** the sheet says `This household is unavailable. Your draft is still here.` and Save is disabled

### Requirement: Interrupted names are kept
The store, category and person name editors and the `Add store` and `Add category` sheets SHALL each keep a name-only draft, keyed to the home and to that editor, under the rules in `editor-drafts`.

#### Scenario: Terminated while renaming
- **WHEN** the user changes a store name in `Rename store`, the app is terminated, and the user opens rename for that store again
- **THEN** the field shows the unsaved name

#### Scenario: Cancelled draft
- **WHEN** the user types a name in `Add person`, taps `Cancel` and opens `Add person` again
- **THEN** the field is empty

### Requirement: Management errors
A failed save from a name editor SHALL leave the data unchanged and show the error's system description in red in that sheet until the next save or the sheet closes. Any other failed management command SHALL leave the data unchanged and raise an alert titled `Couldn’t update stores`, `Couldn’t update categories` or `Couldn’t update people` with `OK` and the error's description, except a category delete or undo refused because it changed, which shows only the household-metadata toast.

#### Scenario: Stale reorder
- **WHEN** a reorder fails because another device added a store
- **THEN** an alert titled `Couldn’t update stores` appears and the order is unchanged

### Requirement: Selection mode
Each screen SHALL have `Select` and an add button labelled `Add store`, `Add category` or `Add person`. `Select` SHALL be enabled when the home is readable and has a record; a row's context `Select` SHALL enter selection mode with that row selected. In selection mode the title SHALL read `<n> Selected`, `Done` SHALL leave, and `Select All` or `Deselect All` SHALL toggle every record.

#### Scenario: Select from the context menu
- **WHEN** the user touches and holds `Produce` and chooses `Select`
- **THEN** the title reads `1 Selected` and tapping `Pantry` makes it `2 Selected`

### Requirement: Selection mode ends on leave or home change
Leaving the screen SHALL clear the selection. A home change SHALL rebuild the screens (app-shell), which ends selection mode and closes any open name editor, delete dialog or batch review. In selection mode a row's context menu SHALL be empty.

#### Scenario: Selection mode ends on leave or home change
- **WHEN** the People rename sheet is open and the user switches home
- **THEN** the sheet closes and selection mode ends

### Requirement: Selection bar
A bottom bar SHALL offer Delete (enabled with a selection), Archive (enabled when a selected record is active), Restore (enabled when one is archived) and Edit (enabled when exactly one is selected, opening its rename sheet). On every screen the whole bar SHALL be disabled while a batch is pending or the home is unreadable. Identifiers SHALL be `shopping.<stores|categories|people>.select`, `.add`, `.done`, `.selectAll`, `.batchDelete`, `.batchArchive`, `.batchRestore` and `.batchEdit`.

#### Scenario: Categories delete one at a time
- **WHEN** two categories are selected
- **THEN** Delete, Edit and `Merge Into` are disabled

#### Scenario: One category selected
- **WHEN** exactly one category is selected in a home with two or more categories
- **THEN** Delete behaves as the row's Delete, and `Merge Into` (identifier `shopping.categories.merge`) is enabled

#### Scenario: Double tap on Archive
- **WHEN** the user selects a store and taps Archive twice quickly
- **THEN** one batch runs, and the bar stays disabled until it finishes

### Requirement: Batch actions
A batch SHALL capture each selected record's revision, then apply only to records unchanged since, counting records that changed or disappeared after the capture as skipped. A selected record already missing or in another home at capture SHALL be left out silently, in no count. Batch Archive and Restore SHALL apply at once. After a batch the app SHALL leave selection mode and show an alert titled `Batch update complete`.

#### Scenario: Record changed after review
- **WHEN** one of two selected people is renamed on another device after the delete dialog appeared, and the user confirms
- **THEN** the unchanged person is processed and the result includes `Skipped 1 changed`

#### Scenario: People batch result
- **WHEN** the user archives two selected people
- **THEN** selection mode ends and an alert titled `Batch update complete` reports the result

### Requirement: Batch delete review
Batch Delete of stores or people SHALL first show a dialog titled `Delete selected stores?` or `Delete selected people?` that counts what will happen and ends `Changes made after this review will be skipped.` Retained records SHALL read `1 will be retained because it is` or `<n> will be retained because they are`. The confirm button SHALL read `Delete`. Categories SHALL have no multi-record delete.

#### Scenario: Delete summary
- **WHEN** the user selects three stores, two unused and one active store in use, and taps Delete
- **THEN** the dialog says `2 will be permanently deleted. 1 will be archived. Changes made after this review will be skipped.`

#### Scenario: Already archived record in a delete
- **WHEN** the selection includes an archived store that is still in use
- **THEN** the dialog counts it as `1 will be retained because it is already in that state or must remain recoverable`

#### Scenario: Two retained records
- **WHEN** the selection includes two archived stores that are still in use
- **THEN** the dialog counts them as `2 will be retained because they are already in that state or must remain recoverable`

#### Scenario: Nothing still available
- **WHEN** no selected record is still available at review
- **THEN** the dialog reads `No selected records are still available. Changes made after this review will be skipped.`

#### Scenario: Mixed batch delete
- **WHEN** the user selects an unused store and a store in use, taps Delete and confirms
- **THEN** the unused store is deleted, the used store is archived, and the result reads `Deleted 1. Archived 1 still in use instead of deleting.`

#### Scenario: Confirm a people delete
- **WHEN** the user selects people and taps Delete
- **THEN** the dialog's confirm button reads `Delete`, as it does for stores

### Requirement: Batch result wording
The batch result SHALL join the parts that apply, in this order, with full stops: `Deleted <n>`, `Archived <n>`, `Archived <n> still in use instead of deleting`, `Restored <n>`, `Retained <n>`, `Skipped <n> changed`, `Skipped <n> unavailable`. When none apply it SHALL read `No items needed changes.`

#### Scenario: Mixed restore
- **WHEN** the user restores a selection of one archived and one active store
- **THEN** the result reads `Restored 1. Retained 1.`

### Requirement: Management haptics
A successful save, archive, restore, category undo or batch archive or restore SHALL play a success haptic. A completed delete, delete-or-archive confirmation, category merge or delete-by-moving, or a refused category undo SHALL play a warning haptic. An editor's `Add store` sheet SHALL play a success haptic when it creates or restores a store, and its `Add category` sheet when it creates a category. Choosing an active store and reorders SHALL play none.

#### Scenario: Delete feedback
- **WHEN** the user confirms `Delete store`
- **THEN** the device plays a warning haptic

#### Scenario: Store created from an editor
- **WHEN** the user saves `Costco` in the item editor's `Add store` sheet
- **THEN** the device plays a success haptic and `Costco` is selected

#### Scenario: Category created from an editor
- **WHEN** the user saves `Bakery` in the item editor's `Add category` sheet
- **THEN** the device plays a success haptic and `Bakery` is selected

### Requirement: Add a store or category from an editor
Catalog item and grocery editors SHALL offer `Add store` and `Add category` sheets that create the record, select it in the editor and close. Saving SHALL always create a new record, even when the name matches an existing one (unlike a category suggestion's `Create`, see household-metadata).

#### Scenario: New category from an editor
- **WHEN** the user saves `Frozen` in `Add category`
- **THEN** a `Frozen` category is created and selected for the item

### Requirement: Editor creation sheet states
The name field SHALL take focus, Save and the keyboard's Done SHALL do nothing while the name is blank, the home is unavailable or a save is running, `Cancel` and swipe-dismiss SHALL be disabled while saving, and a failure SHALL appear in the sheet in red with the draft kept.

#### Scenario: Blank name
- **WHEN** the field holds only spaces
- **THEN** Save is disabled

#### Scenario: Done on a blank name
- **WHEN** the `Add store` field holds only spaces and the user presses the keyboard's Done
- **THEN** nothing is saved and no error appears

### Requirement: Editor creation sheet identifiers
Identifiers SHALL be `shopping.tags.storeName`, `shopping.tags.storeSave`, `shopping.tags.storeCancel`, `shopping.category.name`, `shopping.category.save` and `shopping.category.cancel`.

#### Scenario: Editor creation sheet identifiers
- **WHEN** a UI test opens `Add category`
- **THEN** the field, Save and Cancel have identifiers `shopping.category.name`, `shopping.category.save` and `shopping.category.cancel`

### Requirement: Reuse a store while adding one
The `Add store` sheet SHALL list under `Existing stores` the home's stores whose name contains the typed text, ignoring case, accents, width and repeated spaces. An active store SHALL read `Use <name>` and an archived one `Restore and use <name>`. Choosing one SHALL select it without creating a store.

#### Scenario: Reuse an archived store
- **WHEN** the user types `cost` and chooses `Restore and use Costco`
- **THEN** Costco is restored, placed last among active stores, and selected in the editor

### Requirement: Add store sheet notes
The `Add store` sheet SHALL show `Save store adds it to your household. The item is saved separately.` When the home is not available, it SHALL show `This household is unavailable. Your store draft is still here.` A running save SHALL NOT show that message.

#### Scenario: Home unreadable
- **WHEN** the home's grocery list stops being readable while the sheet is open
- **THEN** the sheet shows the unavailable message and Save is disabled

#### Scenario: Saving
- **WHEN** the user taps Save store and the save is running
- **THEN** Save and the `Existing stores` choices are disabled and the unavailable message is not shown

### Requirement: Offer existing stores in Settings Add store
The Settings `Add store` sheet SHALL list under `Existing stores` the home's stores whose name contains the typed text, matched as in the editor's `Add store` sheet. An active store SHALL read `Use <name>` and close the sheet without creating a store. An archived one SHALL read `Restore <name>`, restore it with a success haptic and close the sheet. Rename sheets SHALL show no suggestions.

#### Scenario: Restore instead of duplicating
- **WHEN** Publix is archived and the user types `pub` in Settings `Add store` and chooses `Restore Publix`
- **THEN** Publix is restored, no new store is created and the sheet closes

#### Scenario: Existing active store
- **WHEN** Costco is active and the user types `costco` in Settings `Add store`
- **THEN** the sheet offers `Use Costco`, and choosing it closes the sheet without creating a store

### Requirement: Batch dropped when the selection changes
On every screen, a batch whose selection changed while its records were being read SHALL be dropped without a change and without a result alert.

#### Scenario: Selection changed during a batch
- **WHEN** the user taps Archive with one store selected and selects another store before the batch applies
- **THEN** neither store is archived and no result alert appears
