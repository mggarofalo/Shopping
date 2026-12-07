# catalog-editor Specification

## Purpose

Covers the editor for a remembered catalog item, opened from the Catalog tab or from `Create “<name>”` in `Add to Groceries`: its fields, duplicate-name handling, saving, saving and adding to the list, archive and restore, errors and drafts.

## Requirements

### Requirement: Catalog editor fields
The editor SHALL be titled `New catalog item` or `Edit catalog item` and offer `Item name` (`shopping.catalog.name`), `Item notes` with placeholder `Saved for future needs` (`shopping.catalog.notes`), `Category` and `Where to buy`. The name field SHALL take focus for a new item, and the keyboard SHALL offer `Done` (`shopping.catalog.keyboardDone`). A new item from Catalog SHALL start with Catalog's search text as its name, no notes, `Uncategorized` and `Any store`.

#### Scenario: New item from a search
- **WHEN** the user searches Catalog for `tahini` and taps `New catalog item`
- **THEN** the editor opens with the name `tahini`

### Requirement: Category choice in the editor
`Category` SHALL offer `Uncategorized`, each active category, `Add category` (`shopping.category.add`) and the suggestion control of `category-intelligence`. The item's current archived category SHALL show as `<name> · Archived`, and a category that no longer exists as `Unavailable category`; neither SHALL be choosable again. A category made with `Add category` SHALL become the choice.

#### Scenario: Archived category kept
- **WHEN** the user edits the notes of an item whose category is archived and saves
- **THEN** the item keeps that category

### Requirement: Where to buy in the editor
`Where to buy` SHALL offer `Add store` (`shopping.tags.addStore`), `Any store` and the active stores, plus any archived store the item already names, labelled `<name> · Archived`. Selection rules are those of `store-eligibility`. A store made or restored with `Add store` SHALL become selected.

#### Scenario: Add a store
- **WHEN** the user creates a store with `Add store` while editing
- **THEN** the new store is selected for the item

### Requirement: Where to buy guidance
The section SHALL show `Can buy at any store; the saved stores remain available if you turn this off.` when `Any store` is on with stores selected, `Choose an active store or turn on Any store.` when only archived stores restrict the item, and `Remove unavailable stores, then choose where to buy.` with `Remove unavailable stores` when a selected store no longer exists.

#### Scenario: Only an archived store
- **WHEN** an item is restricted to one store and that store is archived
- **THEN** the editor shows `Choose an active store or turn on Any store.`

### Requirement: Existing items while typing
While the typed name differs from the edited item's saved name, the editor SHALL list `Existing items`, archived ones included, whose name contains the text, as `Edit <name>` or `Edit <name> (archived)`. Choosing one SHALL replace the form with that item's saved values and edit it instead.

#### Scenario: Switch to the existing item
- **WHEN** a new item's name is `Oat` and the user taps `Edit Oat Milk`
- **THEN** the editor is titled `Edit catalog item` and shows `Oat Milk`'s saved details

### Requirement: Distinct items with the same name
When the typed name equals another item's name, ignoring case, diacritics, width and extra spaces, Save SHALL be disabled until the user turns on `Create a distinct item`, shown with `Use this for an intentional brand or size variant. Existing items stay separate.` Changing the name SHALL turn the toggle off. A rename that keeps the item's own name SHALL NOT need the toggle.

#### Scenario: Exact collision
- **WHEN** the catalog has archived `Oat Milk` and the user types `oat milk` in a new item
- **THEN** Save is disabled until `Create a distinct item` is on

### Requirement: Save a catalog item
`Save` (`shopping.catalog.save`) SHALL be enabled only with a non-blank name, an available home, an existing item when editing, and no unconfirmed name collision. It SHALL write name, notes, category and purchase rules together, replacing what is stored even if another device changed the item while the editor was open. While a write runs, the form, `Cancel` and swipe-dismiss SHALL be disabled. Saving purchase rules SHALL NOT change the item's grocery quantity, notes or urgency.

#### Scenario: New item shown
- **WHEN** the user saves a new item from the Catalog tab
- **THEN** Catalog clears its search and filters, scrolls to the item, highlights it for 3 seconds with the VoiceOver value `Recently added`, and announces `Added <name> to Catalog`

#### Scenario: Item deleted elsewhere
- **WHEN** the edited item is deleted on another device while the editor is open
- **THEN** Save and `Save and Add to List` are disabled and the draft stays on screen

### Requirement: Catalog editor errors
A failed save SHALL keep the form and show the reason in it.

#### Scenario: Only archived stores
- **WHEN** the user saves with `Any store` off and only archived stores selected
- **THEN** the editor says `The household or selected details changed. Review your draft and try again.`

#### Scenario: Store removed
- **WHEN** a selected store was deleted before the save
- **THEN** the editor says `Choose an active store or turn on Any store. Check for unavailable stores.`

#### Scenario: Category unavailable
- **WHEN** a newly chosen category was archived before the save
- **THEN** the editor says `Choose an available category or Uncategorized.`

#### Scenario: Name taken meanwhile
- **WHEN** another item took the same name before the save and the toggle is off
- **THEN** the editor says `An item with this name already exists. Choose it or confirm a distinct item.`

#### Scenario: Item gone during the save
- **WHEN** the item disappears while the save runs
- **THEN** the editor says `This catalog item is no longer available. Your draft has been kept.`

#### Scenario: Home unavailable
- **WHEN** the editor's home is no longer the open, writable home
- **THEN** the editor says `This household is unavailable. Your draft is still here.` and Save is disabled

### Requirement: Save and add to list
The editor SHALL offer `Save and Add to List` (`shopping.catalog.saveAndAddToList`), disabled when Save would be, or when the item is archived. From the Catalog tab it SHALL save, then add the item and show the toast `Added 1.` with `View`, or, when the item already has a grocery, open that grocery in Groceries without creating another.

#### Scenario: Already needed
- **WHEN** the user taps `Save and Add to List` for an item already on the list
- **THEN** the item is saved, no second grocery is created, and Groceries opens the existing grocery

#### Scenario: Add fails after save
- **WHEN** the save succeeds but the add fails
- **THEN** the editor stays open on the saved item with `Saved to Catalog, but couldn’t add to the list. <reason>`

### Requirement: Need again before personal carts
In a home without personal carts, `Save and Add to List` for an item whose grocery is in the cart SHALL ask `Need <name> again?` with `1 in the cart will be needed again. Changes made after this review will be skipped.`, `Need again` and `Cancel`. `Need again` SHALL return the grocery to the list with urgency `Normal` and no person, and close the editor. `Cancel` or dismissing the dialog SHALL close the editor with the item saved and the grocery unchanged.

#### Scenario: Confirmed
- **WHEN** the user confirms `Need again`
- **THEN** the editor closes and the toast reads `Needed again 1.`

### Requirement: Archive and restore from the editor
An existing item SHALL offer `Archive item` or `Restore item` (`shopping.catalog.archive`) with `Archiving hides this catalog item. Groceries already on your list stay there.` Archive SHALL confirm with `Archive this catalog item?`. Restore SHALL apply at once when the form has no edits, and otherwise confirm with `Restore this catalog item?`.

#### Scenario: Immediate restore
- **WHEN** the user restores an archived item without editing the form
- **THEN** the item is restored at once

### Requirement: Archive confirmation
Both alerts SHALL say `Current groceries and saved purchase rules are preserved. Unsaved edits in this form will be discarded.` with the action (`shopping.catalog.confirmArchiveState`) and `Keep editing`. A completed archive or restore SHALL close the editor.

#### Scenario: Archive from the editor
- **WHEN** the user taps `Archive item` and confirms
- **THEN** the item is archived without the unsaved form edits and the editor closes

### Requirement: Catalog editor drafts
In an iCloud home, the form SHALL be kept as a draft on every change, separately for each edited item and with one shared draft for all new items, and restored when that editor opens again, including after relaunch. The restored draft SHALL replace the values the editor would otherwise start with. `Cancel`, a completed save and a completed archive or restore SHALL discard it; a swipe-dismiss SHALL keep it. A device-only home SHALL keep no draft.

#### Scenario: Draft after relaunch
- **WHEN** the user edits an item's notes, the app is quit, and the editor is opened again for that item
- **THEN** the edited notes are restored

#### Scenario: Swiped-away new item returns
- **WHEN** the user types `Apples` in a new item, swipes the editor away and taps `Create “Pears”` in `Add to Groceries`
- **THEN** the editor opens with the `Apples` draft
