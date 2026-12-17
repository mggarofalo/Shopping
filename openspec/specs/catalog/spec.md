# catalog Specification

## Purpose

Covers the Catalog tab: the list of remembered items, search and filters, row actions, adding to and removing from the grocery list, archive and delete rules, and batch actions. The item editor is in `catalog-editor`. The `Add to Groceries` sheet is in `add-to-groceries`.

## Requirements

### Requirement: Catalog items remember reusable details
A catalog item SHALL remember its name, item notes, optional category and purchase rules between purchases. Names and notes SHALL be trimmed and a blank name SHALL be rejected. Catalog items SHALL NOT store urgency, quantity or person; those belong to each grocery need.

#### Scenario: Saved rules reused
- **WHEN** `Paper towels` is restricted to Costco, cleared from the list and added again
- **THEN** the new grocery is still restricted to Costco

### Requirement: Catalog tab listing
The Catalog tab SHALL list the home's active items under category headings: active categories in Settings order, then archived categories, then `Unavailable category`, then `Uncategorized`. Empty headings SHALL be omitted. Within a heading, items SHALL sort by name as the system sorts file names, then by UUID. The list SHALL refresh when the stored data changes, including changes imported from another device.

#### Scenario: Grouped list
- **WHEN** Settings orders Produce before Dairy and the catalog has `Milk` in Dairy, `Basil` in Produce and `Foil` with no category
- **THEN** the headings are Produce, Dairy and Uncategorized in that order

#### Scenario: Item added elsewhere
- **WHEN** another device adds a catalog item and the change is imported while Catalog is open
- **THEN** the item appears without the user leaving the tab

### Requirement: Catalog row content
Each row SHALL show the name, the item notes when not blank, the store summary of `store-eligibility`, and `Archived` for an archived item. VoiceOver SHALL read the name, store summary, notes and `Archived` as one label; the row's value is only `Recently added` after a save. In selection mode a row SHALL only toggle selection, with no swipe, context-menu or accessibility actions. Rows SHALL carry the identifier `shopping.catalog.item.<item UUID>` and the list `shopping.catalog.list`.

#### Scenario: Row with notes
- **WHEN** `Coffee` has notes `Whole bean` and is restricted to Costco
- **THEN** its row shows `Coffee`, `Whole bean` and `Costco`

### Requirement: Catalog load states
While the first read runs, Catalog SHALL show `Loading catalog…` (`shopping.catalog.loading`). A failed read SHALL show `Couldn’t load catalog` with `Try Again` (`shopping.catalog.loadFailed`) and an alert titled `Couldn’t update Catalog`. Two stored items sharing one UUID SHALL fail the whole read, with the alert text `Some shared items have conflicting identities.`

#### Scenario: Empty catalog
- **WHEN** a home has no active catalog items and nothing narrows the list
- **THEN** Catalog shows `No remembered items` with `Save items here to reuse their purchase rules.` and a `New catalog item` button

#### Scenario: Everything filtered out
- **WHEN** search text, the selected store or filters hide every item
- **THEN** Catalog shows `No matching items` with `Your filters may hide saved items.` and `Reset filters`, which clears the search text, store and filters

#### Scenario: Load failure
- **WHEN** Catalog cannot be read
- **THEN** it shows `Couldn’t load catalog` with `Try Again`

### Requirement: Catalog search and store
Catalog search (`Search catalog`) SHALL match item names only, using the text matching of `store-eligibility`. The `Store` menu (`shopping.catalog.store.menu`) SHALL list active stores, show the chosen store's name, and keep only items available there. A `Clear selected store` button (`shopping.catalog.store.clear`) SHALL remove the choice.

#### Scenario: Store narrows the catalog
- **WHEN** the user chooses Costco
- **THEN** Catalog shows `Any store` items and items restricted to Costco, and hides items restricted only to other stores

### Requirement: Catalog filters
The `Filters` button (`shopping.catalog.filters`) SHALL open `Catalog filters` with `Include stores` and `Exclude stores` (active stores), `Categories` (active categories, several allowed), an `Archived` button (`shopping.catalog.archived`), `Reset` (`shopping.catalog.reset`) and `Done`.

#### Scenario: Open filters
- **WHEN** the user taps `Filters`
- **THEN** `Catalog filters` offers store, category and `Archived` choices

### Requirement: Active filter count and chips
The button SHALL read `Filters N`, counting included stores, excluded stores, categories and `Archived`, but not the selected store. `Reset` SHALL clear the filters and selected store, and SHALL be disabled when N is 0. Each active filter SHALL also show as a removable chip (`Includes: <store>`, `Excludes: <store>`, the category name, `Archived`) with the VoiceOver label `Remove filter: <chip>`.

#### Scenario: Several categories
- **WHEN** the user chooses Dairy and Bakery
- **THEN** Catalog shows items in either category and hides uncategorized items

#### Scenario: Archived view is exclusive
- **WHEN** the user turns on `Archived`
- **THEN** Catalog shows only archived items and hides active ones

### Requirement: Catalog filter lifetime
Catalog search and filters SHALL NOT be saved: they SHALL start empty at launch and reset when the home changes. A filtered store or category that stops being active SHALL be dropped from the filters.

#### Scenario: Store archived while selected
- **WHEN** the selected store is archived on another device
- **THEN** Catalog clears the store choice

### Requirement: Catalog search from a system action
A `Search catalog` system action SHALL open the Catalog tab, end selection mode, reset the filters, and put its query in the search field.

#### Scenario: Query delivered
- **WHEN** a catalog search for `milk` is delivered while `Archived` is on
- **THEN** Catalog shows active items matching `milk`

### Requirement: Open an item and row actions
Tapping a row SHALL open the item in the catalog editor, and `New catalog item` (`shopping.catalog.add`) SHALL open an empty editor. Trailing swipe SHALL offer the list action, `Archive` or `Restore`, and `Delete`, without full-swipe. The context menu SHALL offer `Select`, then the same actions.

#### Scenario: Active row
- **WHEN** the user swipes an active item that is not on the list
- **THEN** `Add to list`, `Archive` and `Delete` are offered

### Requirement: Row action accessibility and availability
VoiceOver SHALL offer actions `Archive` or `Restore`, `Add <name> to list` or `Remove <name> from list`, and `Delete <name>`. The list action SHALL be offered only for active items, and only after Catalog has read which items are on the list.

#### Scenario: Archived row
- **WHEN** the user swipes an archived item
- **THEN** the actions are `Restore` and `Delete`

#### Scenario: List membership unreadable
- **WHEN** the items load but their list membership cannot be read
- **THEN** an alert titled `Couldn’t update Catalog` appears, no list action is offered, and items can still be opened, archived and deleted

### Requirement: Add to list from Catalog
An item with no active grocery SHALL offer `Add to list`. It SHALL create a grocery with the item's name, its notes as purchase notes, urgency `Normal`, no quantity and no person, whatever store Catalog has selected. The app SHALL stay on Catalog and show the toast `Added 1.` with `View` (`shopping.catalog.viewNeed`), which switches to Groceries and opens that grocery. With personal carts, a need already fulfilled by a household checkout SHALL NOT count as on the list.

#### Scenario: Add and view
- **WHEN** the user adds `Eggs` from Catalog and taps `View`
- **THEN** Groceries opens the `Eggs` grocery in its editor

#### Scenario: Already on the list
- **WHEN** a stale `Add to list` runs for an item that is already needed
- **THEN** the toast reads `Already on the grocery list` and nothing changes

#### Scenario: Item gone since the row was drawn
- **WHEN** a stale `Add to list` runs for an item that was deleted
- **THEN** the notice toast reads `This catalog item is no longer available.`

#### Scenario: Item archived since the row was drawn
- **WHEN** a stale `Add to list` runs for an item that was archived
- **THEN** the notice toast reads `Restore this catalog item before adding it.`

### Requirement: Remove from list in Catalog
An item with one active grocery SHALL offer `Remove from list`. It SHALL clear the grocery the row captured, keep the catalog item, stay in Catalog and show `Removed from grocery list` with `Undo` (`shopping.catalog.undoRemove`) for 10 seconds. A grocery that changed since the row was read SHALL NOT be removed.

#### Scenario: Remove and undo
- **WHEN** the user removes `Eggs` from the list in Catalog and taps `Undo`
- **THEN** the same `Eggs` grocery returns and the user is still in Catalog

#### Scenario: Undo blocked
- **WHEN** the grocery changed after removal and the user taps `Undo`
- **THEN** an alert says `The grocery changed after removal and could not be restored. Review the current list.`

#### Scenario: Stale removal
- **WHEN** the grocery was edited after Catalog read it and the user taps `Remove from list`
- **THEN** an alert says `The household or selected details changed. Try again.` and the grocery stays

### Requirement: Duplicate groceries block the list action
An item with more than one active grocery SHALL offer `Review duplicates` instead of `Add to list` or `Remove from list`. Choosing it SHALL only show an alert titled `Couldn’t update Catalog` that says `This item has multiple grocery entries. Review them in Groceries before removing it here.`

#### Scenario: Duplicates
- **WHEN** a sync left two active `Milk` groceries and the user taps `Review duplicates` on `Milk`
- **THEN** the alert appears and both groceries stay unchanged

### Requirement: Archive and restore catalog items
Archiving a catalog item SHALL remove it from the active Catalog, suggestions and `Add to Groceries`, and SHALL leave its existing grocery active with its purchase rules. An archived item SHALL NOT create new demand. `Archive` and `Restore` from a row SHALL apply at once, without confirmation.

#### Scenario: Archive keeps the grocery
- **WHEN** `Milk` is on the list and the user archives `Milk` in Catalog
- **THEN** the `Milk` grocery stays on the list and in its store views

### Requirement: Delete catalog items only without history
Deleting SHALL permanently remove a catalog item only when no grocery, current or past, refers to it. Otherwise an active item SHALL be archived and an archived item SHALL be kept. The app SHALL show which will happen before acting.

#### Scenario: No history
- **WHEN** the user deletes an item that was never on the list
- **THEN** the alert `Delete <name>?` says `This item has no grocery history and will be permanently removed from Catalog.` with `Delete item` and `Cancel`

#### Scenario: Item with history
- **WHEN** the user deletes `Milk`, which was bought last week
- **THEN** the alert `Archive Milk?` says `A grocery still uses this catalog item. Archiving keeps that grocery and its saved details available for recovery.` with `Archive item` and `Cancel`

#### Scenario: Archived item with history
- **WHEN** the user deletes an archived item that has grocery history
- **THEN** the alert `Can’t delete <name>` says `A grocery still uses this archived item, so its saved details must remain available for recovery.` with `OK`

#### Scenario: Grocery appears after preview
- **WHEN** a grocery began using the item after the delete preview and the user confirms
- **THEN** the item is archived and the alert `Catalog item archived` says `A grocery began using this item, so it was archived instead of permanently deleted.`

### Requirement: Stale delete is refused
The command SHALL change nothing if the item was edited, archived or restored since that preview, raising `Couldn’t update Catalog` with `The household or selected details changed. Try again.`, or `This catalog item is no longer available.` when the item is gone.

#### Scenario: Stale delete is refused
- **WHEN** the user previews deleting `Milk` and another device renames it before the user confirms
- **THEN** nothing changes and `Couldn’t update Catalog` says `The household or selected details changed. Try again.`

### Requirement: Catalog selection mode
`Select` (`shopping.catalog.select`, disabled with no visible items) or a row's context `Select` SHALL start selection mode with the title `N Selected`, `Select All` / `Deselect All` (`shopping.catalog.selectAll`), `Done` (`shopping.catalog.done`) and a bottom bar of Delete, Archive, Restore and Add (`shopping.catalog.batchDelete`, `.batchArchive`, `.batchRestore`, `.batchAdd`).

#### Scenario: Start from a row
- **WHEN** the user chooses `Select` from a row's context menu
- **THEN** selection mode starts with that row selected and the title `1 Selected`

### Requirement: Selection mode enablement and exit
Delete SHALL need a selection; Archive and Add SHALL need a selected active item; Restore SHALL need a selected archived item. Items hidden by search or filters SHALL leave the selection. Leaving the tab or changing home SHALL end selection mode.

#### Scenario: Active view
- **WHEN** two active items are selected
- **THEN** Delete, Archive and Add are enabled and Restore is disabled

#### Scenario: Filter hides a selected item
- **WHEN** a search hides one of two selected items
- **THEN** the title reads `1 Selected`

### Requirement: Batch archive, restore and delete
Archive and Restore SHALL apply at once. Delete SHALL first ask `Delete selected catalog items?`, reading `No selected records are still available. Changes made after this review will be skipped.` when nothing selected is left, and otherwise listing the counts that `will be permanently deleted`, `will be archived` and `will be retained because it is already in that state or must remain recoverable`, ending `Changes made after this review will be skipped.`, with `Delete` and `Cancel`.

#### Scenario: Immediate archive
- **WHEN** the user selects two active items and taps Archive
- **THEN** both are archived without a dialog

### Requirement: Batch results
Batches SHALL follow metadata-management's Batch actions capture rule, and the result SHALL use its Batch result wording, shown as a toast rather than an alert; selection mode SHALL end.

#### Scenario: Batch delete
- **WHEN** the user deletes one never-used item and one item with grocery history
- **THEN** the first is removed, the second is archived, and the toast reads `Deleted 1. Archived 1 still in use instead of deleting.`

### Requirement: Batch add to list
Add SHALL first ask `Add selected items to list?` with `Add to list` and `Cancel`, listing the counts that `will be added`, `already on the list will be kept`, `in the cart will be needed again` (before personal carts only), `archived will be skipped`, ending `Changes made after this review will be skipped.`, or reading `No selected items are available. Changes made after this review will be skipped.` when nothing can be added.

#### Scenario: Review first
- **WHEN** the user selects items and taps Add
- **THEN** nothing is added until the user confirms

### Requirement: Batch add results
Items changed since the review SHALL be skipped. The toast SHALL join, in order and with full stops, `Added N`, `Needed again N`, `Already on list N`, `Skipped N archived`, `Skipped N changed` and `Skipped N unavailable`, or read `No catalog items were added.`, with `View` for the first added or renewed grocery, and selection mode SHALL end.

#### Scenario: Batch add
- **WHEN** the user selects three active items, one already on the list, and taps Add
- **THEN** the dialog says `2 will be added. 1 already on the list will be kept. Changes made after this review will be skipped.`, and confirming adds two groceries

#### Scenario: Renew a carted item before personal carts
- **WHEN** a selected item's grocery is in the cart of a home without personal carts and the user confirms
- **THEN** that grocery returns to the list with urgency `Normal` and no person

### Requirement: Batch add refuses duplicate groceries
If any selected item has duplicate active groceries, nothing SHALL be added and an alert titled `Couldn’t update Catalog` SHALL show the system's error text.

#### Scenario: Batch add refuses duplicate groceries
- **WHEN** a selected item has two active groceries and the user confirms Add
- **THEN** nothing is added and `Couldn’t update Catalog` shows the system's error text

### Requirement: Catalog actions stay in their home
An action started in one home SHALL NOT write after the user has changed home. A confirmed single delete SHALL report `Return to the household where you started this change.`, list removal `The household changed. Select the item again.` and a confirmed add `The household changed. Select the items again.` Batch archive, restore and delete started in another home SHALL end selection mode and write nothing, with no message.

#### Scenario: Undo after switching home
- **WHEN** the user removes a grocery in Catalog and switches home while the toast is showing
- **THEN** the toast and its `Undo` are gone and nothing is restored

#### Scenario: Batch after switching home
- **WHEN** a batch delete review is open and the user switches home
- **THEN** selection mode ends, nothing is written and no message appears

### Requirement: Catalog Undo after a home switch
An Undo run without its list SHALL report `Return to the household where you removed the item to undo it.`; a home switch discards the Undo toast itself (app-shell).

#### Scenario: Catalog Undo after a home switch
- **WHEN** an Undo command runs for a removal whose list is no longer the selected one
- **THEN** nothing is restored and the app says `Return to the household where you removed the item to undo it.`

### Requirement: Catalog haptics
After a committed write in the same home, Catalog SHALL play a warning haptic for a single or batch Delete (including one that archived instead) and for `Remove from list`; a success haptic for batch Archive or Restore, and for an add, `Need again`, batch Add or the editor's `Save and Add to List` that added or renewed something, otherwise a light haptic. Row Archive and Restore and `Undo`, including a refused Undo, SHALL play none.

#### Scenario: Remove from list
- **WHEN** the user taps `Remove from list` on `Eggs`
- **THEN** the device plays a warning haptic

### Requirement: Catalog Undo waits for the restore
`Undo` on the `Removed from grocery list` toast SHALL restore off the main actor and keep the toast, ignoring further taps on it, until the restore returns. The toast SHALL close once the restore returns, including when nothing could be restored. If the restore throws, the toast SHALL stay so `Undo` can be tried again, and while Catalog is open the alert `Couldn’t update Catalog` SHALL show the error.

#### Scenario: Undo failure keeps the toast
- **WHEN** the user taps `Undo` while Catalog is open and the restore throws
- **THEN** the alert `Couldn’t update Catalog` appears and the `Removed from grocery list` toast with `Undo` stays

#### Scenario: Undo closes the toast after the restore
- **WHEN** the user taps `Undo` and the grocery is restored
- **THEN** the toast closes only after the grocery has returned to the list

#### Scenario: Undo from a replaced screen
- **WHEN** the user taps `Undo` after the Catalog screen that removed the grocery was replaced
- **THEN** nothing is restored and the toast stays
