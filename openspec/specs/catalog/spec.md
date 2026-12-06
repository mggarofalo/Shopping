# catalog Specification

## Purpose

Covers the Catalog tab and the Add to Groceries browser: remembered items and their reusable details, search and filters, the catalog editor, archive and delete rules, adding to and removing from the list, and batch actions.

## Requirements

### Requirement: Catalog items remember reusable details
A catalog item SHALL remember its name, item notes, optional category and purchase rules between purchases. Names and notes SHALL be trimmed and a blank name SHALL be rejected. Catalog items SHALL NOT store urgency, quantity or person; those belong to each grocery need.

#### Scenario: Saved rules reused
- **WHEN** `Paper towels` is restricted to Costco, cleared from the list and added again
- **THEN** the new grocery is still restricted to Costco

### Requirement: Catalog tab listing
The Catalog tab SHALL list the home's items grouped like Groceries: active categories in Settings order, then archived categories, then `Unavailable category`, then `Uncategorized`; within a section items SHALL sort by name, then UUID. Rows SHALL show the name, notes, the store summary and, for archived items, `Archived`. Changing home SHALL reset Catalog's filters and selection.

#### Scenario: Empty catalog
- **WHEN** a new home has no catalog items
- **THEN** Catalog shows `No remembered items` with `Save items here to reuse their purchase rules.` and a `New catalog item` button

#### Scenario: Everything filtered out
- **WHEN** search, store or filters hide every item
- **THEN** Catalog shows `No matching items` with `Your filters may hide saved items.` and `Reset filters`

#### Scenario: Load failure
- **WHEN** Catalog cannot be read
- **THEN** it shows `Couldn’t load catalog` with `Try Again`

### Requirement: Catalog search, store and filters
Catalog search (`Search catalog`) SHALL match item names only. The `Store` menu SHALL narrow items by availability at the selected store before other filters apply. The `Catalog filters` sheet SHALL offer `Include stores`, `Exclude stores`, multiple `Categories` and an `Archived` toggle. Uncategorized items SHALL NOT match a non-empty category filter. The `Filters N` count SHALL count included stores, excluded stores, categories and `Archived`, but not the selected store.

#### Scenario: Several categories
- **WHEN** the user chooses Dairy and Bakery
- **THEN** Catalog shows items in either category and hides uncategorized items

#### Scenario: Archived view is exclusive
- **WHEN** the user turns on `Archived`
- **THEN** Catalog shows only archived items and hides active ones

### Requirement: Create and edit catalog items
The editor SHALL be titled `New catalog item` or `Edit catalog item` and offer `Item name`, `Item notes`, `Category` and `Where to buy`. A new item SHALL start with Catalog's search text as its name and `Any store`. While the user types, the editor SHALL list `Existing items` (archived ones included) whose normalised name contains the text, each with `Edit <name>` or `Edit <name> (archived)`.

#### Scenario: Exact collision
- **WHEN** the catalog has archived `Oat Milk` and the user types `oat milk` in a new item
- **THEN** Save is disabled until `Create a distinct item` is turned on, and the toggle turns off again if the name changes

#### Scenario: New item shown
- **WHEN** the user saves a new catalog item
- **THEN** Catalog resets its filters, scrolls to the item and VoiceOver announces `Added <name> to Catalog`

### Requirement: Save and add to list
The editor SHALL offer `Save and Add to List`, disabled for an archived item. After saving, it SHALL add the item to the grocery list, or open the existing grocery in Groceries when the item is already needed.

#### Scenario: Already needed
- **WHEN** the user taps `Save and Add to List` for an item already on the list
- **THEN** the item is saved, no second grocery is created, and Groceries shows the existing grocery

#### Scenario: Add fails after save
- **WHEN** the save succeeds but the add fails
- **THEN** the editor stays open with `Saved to Catalog, but couldn’t add to the list. <reason>`

### Requirement: Catalog editor errors
Editor errors SHALL keep the draft and explain the problem in the editor.

#### Scenario: Store unavailable
- **WHEN** a save names no active store and `Any store` is off
- **THEN** the editor says `Choose an active store or turn on Any store. Check for unavailable stores.`

#### Scenario: Category unavailable
- **WHEN** the chosen category was archived meanwhile
- **THEN** the editor says `Choose an available category or Uncategorized.`

#### Scenario: Scope changed
- **WHEN** the home or the item changed during the save
- **THEN** the editor says `The household or selected details changed. Review your draft and try again.`

#### Scenario: Item gone
- **WHEN** the edited item was deleted on another device
- **THEN** the editor says `This catalog item is no longer available. Your draft has been kept.`

### Requirement: Catalog editor drafts
Catalog editor drafts SHALL be saved per home and item and restored when the editor reopens, including after relaunch. `Cancel` and a completed save SHALL discard them.

#### Scenario: Draft after relaunch
- **WHEN** the user edits notes, the app is quit, and the editor is opened again for that item
- **THEN** the edited notes are restored

### Requirement: Archive and restore catalog items
Archiving a catalog item SHALL remove it from the active Catalog, suggestions and Add to Groceries, and SHALL leave its existing grocery active with its purchase rules. An archived item SHALL NOT create new demand. Swipe and context-menu Archive or Restore SHALL apply immediately; restoring an item with no unsaved edits from the editor SHALL also apply at once.

#### Scenario: Archive keeps the grocery
- **WHEN** `Milk` is on the list and the user archives `Milk` in Catalog
- **THEN** the `Milk` grocery stays on the list and in its store views

#### Scenario: Archive from the editor
- **WHEN** the user taps `Archive item` in the editor
- **THEN** the alert `Archive this catalog item?` says `Current groceries and saved purchase rules are preserved. Unsaved edits in this form will be discarded.`

### Requirement: Delete catalog items only without history
Deleting SHALL permanently remove a catalog item only when no grocery, current or past, refers to it. Otherwise an active item SHALL be archived and an archived item SHALL be kept. The app SHALL preview which will happen, and the command SHALL fail with `scopeChanged` if the item changed since the preview.

#### Scenario: No history
- **WHEN** the user deletes an item that was never on the list
- **THEN** the alert `Delete <name>?` says `This item has no grocery history and will be permanently removed from Catalog.`

#### Scenario: Item with history
- **WHEN** the user deletes `Milk`, which was bought last week
- **THEN** the alert `Archive Milk?` says `A grocery still uses this catalog item. Archiving keeps that grocery and its saved details available for recovery.`

#### Scenario: Archived item with history
- **WHEN** the user deletes an archived item that has grocery history
- **THEN** the alert `Can’t delete <name>` says `A grocery still uses this archived item, so its saved details must remain available for recovery.`

#### Scenario: Grocery appears after preview
- **WHEN** a grocery began using the item after the delete preview
- **THEN** the item is archived and the alert `Catalog item archived` says `A grocery began using this item, so it was archived instead of permanently deleted.`

### Requirement: Add to list from Catalog
Each active Catalog row SHALL offer `Add to list` when the item has no active grocery. Add SHALL create a grocery with the item's name, its notes as purchase notes and urgency `Normal`, and show a toast with `View`, which opens the grocery in Groceries.

#### Scenario: Already on the list
- **WHEN** a stale Add runs for an item that is already needed
- **THEN** the toast reads `Already on the grocery list` and the user stays in Catalog

### Requirement: Remove from list in Catalog
Each active Catalog row SHALL offer `Remove from list` when the item has one active grocery. Remove SHALL clear the captured grocery, keep the catalog item, stay in Catalog and show `Removed from grocery list` with `Undo`. When the item has more than one active grocery, the row SHALL offer `Review duplicates` instead.

#### Scenario: Remove and undo
- **WHEN** the user swipes `Remove from list` on `Eggs` in Catalog and taps Undo
- **THEN** the same `Eggs` grocery returns and the user is still in Catalog

#### Scenario: Undo blocked
- **WHEN** the grocery changed after removal and the user taps Undo
- **THEN** the app says `The grocery changed after removal and could not be restored. Review the current list.`

#### Scenario: Duplicates
- **WHEN** the user taps `Review duplicates`
- **THEN** an alert says `This item has multiple grocery entries. Review them in Groceries before removing it here.`

### Requirement: Catalog selection and batch actions
Catalog SHALL support selection mode with `Select`, `Select All` / `Deselect All` and `Done`, and a bottom bar with Delete, Archive, Restore and Add. Archive and Restore SHALL apply immediately; Delete and Add SHALL confirm first with a summary. Every batch SHALL skip items changed or removed since the preview and report them. A batch Add SHALL fail entirely when any selected item has duplicate active groceries.

#### Scenario: Batch add
- **WHEN** the user selects four items (two new, one already on the list, one archived) and taps Add
- **THEN** the dialog `Add selected items to list?` says `2 will be added. 1 already on the list will be kept. 1 archived will be skipped. Changes made after this review will be skipped.`, and confirming adds two groceries

#### Scenario: Batch delete
- **WHEN** the user selects items and taps Delete
- **THEN** the dialog `Delete selected catalog items?` summarises what will be deleted, archived or retained

### Requirement: Add to Groceries browser
The Groceries `Add item` button SHALL open `Add to Groceries`, a catalog search that starts with the Groceries search text and shows active items allowed by the current store, filters and `Urgent only` (under `Urgent only`, only items whose active grocery is Urgent). Each row SHALL show `On grocery list` or `In cart` when it applies. Choosing an item SHALL add it, or open its existing grocery in the editor, and SHALL NOT create a second grocery. A `For` picker SHALL assign an active person.

#### Scenario: Existing grocery focused
- **WHEN** the user chooses `Milk`, which is already on the list
- **THEN** the sheet closes and the existing `Milk` grocery opens in the editor

#### Scenario: One-time from search
- **WHEN** the user taps `Add One-Time Item` after searching `candles`
- **THEN** the one-time editor opens with `candles` and no catalog item is created

### Requirement: Create from Add to Groceries
When the search text is not blank, `Create “<name>”` SHALL open the catalog editor prefilled with the name (whitespace collapsed, first letter capitalised), the Groceries category, and the selected and included stores minus excluded ones (or `Any store` when none remain), offering only Save and Add.

#### Scenario: Create from search
- **WHEN** Costco is selected and the user searches `  sparkling   water` and taps Create
- **THEN** the editor opens with name `Sparkling water` restricted to Costco
