# add-to-groceries Specification

## Purpose

Covers the `Add to Groceries` sheet: searching the remembered catalog from the Groceries tab, adding or opening an item, assigning a person, creating a new item, and starting a one-time grocery.

## Requirements

### Requirement: Opening the sheet
The Groceries `Add item` button SHALL open `Add to Groceries` with a `Search catalog` field, already focused, holding the Groceries search text as ordinary, editable search text, and a `Cancel` button (`shopping.grocery.catalogCancel`). The sheet SHALL keep the store, include and exclude stores, category and `Urgent only` that Groceries had when it opened.

#### Scenario: Search carried over
- **WHEN** Groceries is searching `yog` and the user taps `Add item`
- **THEN** the sheet opens with `yog` in its search field

### Requirement: Result rows
Each row SHALL show the name, `On grocery list` or `In cart` when the item has one active grocery, and its store summary, built exactly as a Catalog row's (store-eligibility), so an archived store reads `<name> (archived)`.

#### Scenario: In cart
- **WHEN** `Milk` is in the shopper's cart
- **THEN** its row shows `In cart` and is labelled `Edit Milk`

#### Scenario: Item with duplicate groceries
- **WHEN** an item has two active groceries and the user chooses it
- **THEN** the alert `Couldn’t add item` shows the system's error text and nothing changes

#### Scenario: Archived-only restriction
- **WHEN** an item is restricted only to Costco, which is archived, and no store is selected
- **THEN** its row reads `Costco (archived)`, as in Catalog

### Requirement: Items with duplicate groceries
An item with more than one active grocery SHALL be listed as `Add <name>` with no status. The VoiceOver label SHALL be `Add <name>` or `Edit <name>`, and the identifier `shopping.grocery.catalogResult.<item UUID>`.

#### Scenario: Items with duplicate groceries
- **WHEN** an item has two active groceries
- **THEN** its row reads `Add <name>` with no status

### Requirement: Choosing an item
Choosing an item with no active grocery SHALL add one with empty purchase notes, urgency `Normal` and the chosen person, and close the sheet; the item's own notes stay on the item. Choosing an item that has one SHALL close the sheet and open that grocery in its editor without creating a second.

#### Scenario: Existing grocery focused
- **WHEN** the user chooses `Milk`, which is already on the list
- **THEN** the sheet closes and the existing `Milk` grocery opens in the editor

#### Scenario: Item changed meanwhile
- **WHEN** another device renamed the item before the tap was applied
- **THEN** the alert says `The household or selected details changed. Review your draft and try again.`

### Requirement: Choice checked against the row
If the item's active grocery is not the one the row showed, the choice SHALL open the current grocery without writing and without applying the person. The choice SHALL be refused when the item changed, no longer matches the store, filters, search or category, the home changed, or the grocery the row showed is gone. A refusal SHALL show the alert `Couldn’t add item` and keep the sheet open.

#### Scenario: Choice checked against the row
- **WHEN** the row showed no grocery for `Milk` but another device added one before the tap
- **THEN** the sheet closes and the new `Milk` grocery opens without a write

### Requirement: Assign a person
When the home has an active person, the sheet SHALL offer a `For` picker (`shopping.grocery.catalogPerson`) under `Person`, starting at `No person`. The person SHALL be given to a new grocery. If the user has changed the picker, choosing an item already on the list SHALL also replace that grocery's person with the choice, including `No person`.

#### Scenario: Reassign an existing grocery
- **WHEN** the user picks `Sam` in `For` and chooses `Milk`, already on the list
- **THEN** the `Milk` grocery is assigned to Sam and opens in the editor

### Requirement: Chosen person becomes unavailable
If the chosen person becomes unavailable, the picker SHALL show `Person unavailable` with `This person is no longer available. Choose another person or No person.`, and items, `Create` and `Add One-Time Item` SHALL be disabled.

#### Scenario: Person archived
- **WHEN** the chosen person is archived on another device
- **THEN** the picker shows `Person unavailable` and no item can be chosen

### Requirement: Create a new item from the search
When the search text is not blank, the sheet SHALL offer `Create “<name>”` (`shopping.grocery.catalogAddNew`), where the name has extra spaces removed and its first letter capitalised. It SHALL open the catalog editor with that name, the captured category, and the captured selected and included stores minus excluded ones, or `Any store` when none remain. The editor SHALL offer `Save and Add to List` and not `Save`.

#### Scenario: Create from search
- **WHEN** Costco is selected and the user searches `  sparkling   water` and taps `Create “Sparkling water”`
- **THEN** the editor opens with the name `Sparkling water` restricted to Costco

#### Scenario: System creation
- **WHEN** a Siri handoff asks the app to create `Space pears`
- **THEN** `Add to Groceries` opens with the new-item editor already showing `Space pears`

### Requirement: Adding the created item
After the editor saves, the new grocery SHALL get the chosen person, and urgency `Urgent` when the sheet is under `Urgent only`, otherwise `Normal`.

#### Scenario: Urgent view
- **WHEN** `Urgent only` is on and the user creates and adds `Ice`
- **THEN** the `Ice` grocery is `Urgent`

### Requirement: The created item must match the sheet
The saved item SHALL still have to match the captured store filters, category and `Urgent only`, but not any search text. If it does not, the item SHALL stay saved, nothing SHALL be added, and the editor SHALL say `Saved to Catalog, but couldn’t add to the list.` followed by `Skipped 1 unavailable at this store.` when the selected store cannot sell it, or `It doesn’t match the filters Groceries is showing.` otherwise. A saved item already on the list SHALL be opened instead of added.

#### Scenario: Renamed before saving
- **WHEN** the user searches `sparkling watr`, taps Create, corrects the name to `Sparkling water` and saves
- **THEN** the catalog item is saved and added to the list

#### Scenario: Category changed before saving
- **WHEN** Groceries shows only `Dairy`, the user taps Create, changes the category to `Bakery` and saves
- **THEN** the catalog item is saved, no grocery is added, and the editor says `Saved to Catalog, but couldn’t add to the list. It doesn’t match the filters Groceries is showing.`

#### Scenario: Chosen item is already in the cart
- **WHEN** in a home without personal carts, the editor is switched to an existing item whose grocery is in the cart and saved
- **THEN** the editor says `Saved to Catalog, but couldn’t add to the list. This item is already in the cart. Choose it from the search results to view it.`

### Requirement: Start a one-time grocery
The sheet SHALL always offer `Add One-Time Item` (`shopping.grocery.addOneTime`) under `One-time`. It SHALL close the sheet and open the grocery editor as a one-time item with the search text as its name and the chosen person, creating no catalog item.

#### Scenario: One-time from search
- **WHEN** the user searches `candles` and taps `Add One-Time Item`
- **THEN** the editor opens as a one-time item named `candles` and nothing is saved yet

### Requirement: Add to Groceries haptics
Applying a result, whether it adds, renews or opens an existing grocery, SHALL play a success haptic.

#### Scenario: Add an item
- **WHEN** the user taps `Add Milk`
- **THEN** the device plays a success haptic

### Requirement: Search results
The sheet SHALL list active catalog items allowed by the captured store filters and category, grouped and sorted like the Catalog tab, whose names contain the sheet's search text, plus up to 5 whose names are close spellings of it (the grocery editor's fuzzy rule). `Create` SHALL stay offered. Under `Urgent only` it SHALL list only items whose active grocery is `Urgent`. With no result it SHALL show the system's no-search-results view.

#### Scenario: Store scope
- **WHEN** Costco is selected in Groceries
- **THEN** items restricted only to other stores are not listed

#### Scenario: Carried-over search replaced
- **WHEN** the sheet opened with `mil` and the user replaces it with `eggs`
- **THEN** saved items containing `eggs` are listed and `Create “Eggs”` is offered

#### Scenario: Misspelled search
- **WHEN** `Banana` is saved and the user searches `bananna`
- **THEN** `Add Banana` is listed and `Create “Bananna”` is still offered
