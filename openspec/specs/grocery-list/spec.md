# grocery-list Specification

## Purpose

Covers the Groceries tab: what the shared list shows, category grouping, row content, list states, the store picker and filters, sharing a store's list as text, row actions, the item editor and its drafts, and Recently cleared.

## Requirements

### Requirement: One shared list projected through store filters
The Groceries tab SHALL show the home's single shared grocery list: active needs of the selected home's list that are outstanding and not in the current shopper's cart. With personal carts set up, outstanding SHALL mean not yet fulfilled for this shopper, and only this shopper's cart entries SHALL be hidden. Before setup, needs with the legacy cart flag SHALL be hidden instead. Selecting a store SHALL filter this list and SHALL NOT create a store-owned list or trip.

#### Scenario: Another shopper's cart
- **WHEN** another shopper has `Milk` in their cart
- **THEN** `Milk` stays on my Groceries list with the note `In cart: Another shopper`

#### Scenario: My cart
- **WHEN** I move `Milk` to my cart
- **THEN** `Milk` leaves my Groceries list and appears in My cart

### Requirement: Grouping by category in Settings order
Groceries and In cart SHALL group rows by category: active categories in Settings order, then archived categories in the same order, then `Unavailable category` for needs whose category is not a valid category of the home, then `Uncategorized`. Empty groups SHALL be omitted. Within a group, Urgent needs SHALL come first, then rows SHALL sort by name, case-insensitively, then by UUID. Purchase rules SHALL NOT create groups.

#### Scenario: Group order
- **WHEN** Settings orders categories Produce, Dairy, and Bakery is archived, and the list has items in all three plus one uncategorized item
- **THEN** the sections are Produce, Dairy, Bakery, Uncategorized

#### Scenario: Urgent first
- **WHEN** the Dairy section holds `Butter` (Normal) and `Yogurt` (Urgent)
- **THEN** `Yogurt` is listed before `Butter`

### Requirement: Row content
Each row SHALL show the name, the quantity as `N×` only when a quantity is set, the purchase-rule summary, the purchase notes, a `One-time` label for one-time needs, and the assigned person in parentheses after the name. An Urgent need SHALL show the urgent symbol and include `Urgent` in its accessibility value.

#### Scenario: Assigned person
- **WHEN** `Milk` is assigned to Alex
- **THEN** the row reads `Milk (Alex)`, or `Milk (Alex (archived))` after Alex is archived, or `Milk (Person unavailable)` when the person is not valid in this home

### Requirement: Selected-store row symbols
When a store is selected, each row SHALL show a symbol before its store summary: a closed padlock for `Only buy here` and an open padlock for `Can buy here`, with the title in the row's accessibility value. Without a selected store, rows SHALL show no symbol.

#### Scenario: Selected-store symbol
- **WHEN** Costco is selected and `Paper towels` may only be bought at Costco
- **THEN** its row shows the closed padlock and VoiceOver reads `Only buy here`

### Requirement: List states
Groceries SHALL show `Loading groceries…` until the first read for the current home completes, and `Couldn’t load groceries` with `Try Again` when a list that never loaded fails. After a successful load, a failed or partial read SHALL keep the last rows and show `Showing the last list that loaded` with the read's message and `Try Again`.

#### Scenario: Empty list
- **WHEN** nothing is outstanding
- **THEN** the screen shows `Your grocery list`, `Add an item to get started.` and `Add item`

#### Scenario: Filters hide everything
- **WHEN** the list has items but `Urgent only` matches none
- **THEN** the screen shows `No matching groceries`, `Try All, another store, search, or filters. Your shared grocery list is unchanged.` and `Reset filters`

### Requirement: Store picker and counts
The `Store` control SHALL show the selected store's name, or `Store` when none is selected, and open a `Stores` sheet listing active stores in Settings order. Each store SHALL show its `Only buy here` and `Can buy here` counts over every outstanding need not in my cart, before other filters, skipping unresolved needs. Choosing a store SHALL select it and close the sheet. `Clear selected store` SHALL return to all stores; there SHALL be no `All` row.

#### Scenario: Counts ignore search
- **WHEN** the user searches `milk` and opens the store picker
- **THEN** each store's counts still reflect the whole outstanding list

### Requirement: Filters sheet
The `Filters` button SHALL read `Filters N` when N filters are active, counting each included store, each excluded store, `Urgent only` and a category as one. The sheet SHALL offer `Urgent only`, a single `Category` choice with `Any category`, `Include stores` and `Exclude stores`, plus `Reset filters` and `Done`. Active filters SHALL also appear as removable chips (`Urgent`, the category name, `Includes <store>`, `Excludes <store>`).

#### Scenario: Filter count
- **WHEN** the user includes Costco, excludes Publix and turns on Urgent only
- **THEN** the button reads `Filters 3`

### Requirement: Filters persist per home
The selected store, include and exclude stores, `Urgent only` and category SHALL be saved on the device per home and restored when that home is selected again. Stores and categories that are no longer active SHALL be dropped from the saved filter. Search text SHALL NOT be saved; it SHALL be shared between Groceries, In cart and My cart and cleared when the home changes.

#### Scenario: Switching homes
- **WHEN** the user selects Costco in Home A, switches to Home B and back to Home A
- **THEN** Costco is selected again in Home A and Home B keeps its own filter

#### Scenario: Archived store dropped
- **WHEN** the saved filter selects Costco and Costco is archived
- **THEN** no store is selected

### Requirement: Search
Groceries SHALL offer a search field with the prompt `Search groceries`, pinned in the navigation drawer below the title, that narrows rows by name.

#### Scenario: Search narrows
- **WHEN** the user types `ban`
- **THEN** only rows whose names contain `ban`, such as `Bananas`, remain

### Requirement: Share a store's list as text
When a store is selected, the toolbar SHALL offer `Share store list`. It SHALL share the names of every outstanding need not in my cart that is available at that store, ignoring search, category, urgency, include and exclude filters, one name per line in list order, with no headings, quantities or de-duplication. Newlines inside a name SHALL become spaces. The button SHALL be disabled when there is nothing to share.

#### Scenario: Filters ignored
- **WHEN** Costco is selected, the search is `milk`, and Costco has `Milk` and `Eggs` outstanding
- **THEN** the shared text is two lines, `Milk` and `Eggs`, in list order

### Requirement: Row actions
Tapping a row SHALL open its editor. The trailing swipe SHALL offer `In cart` (or `Remove from cart`) and `Remove`; a full swipe SHALL perform the cart action. Moving to the cart SHALL show `<name> moved to In cart.`, coalescing to `N items moved to In cart.` Remove SHALL happen without confirmation and show `Item removed` with `Undo`. Repeated taps while a change is pending SHALL be ignored.

#### Scenario: Swipe remove and undo
- **WHEN** the user swipes `Remove` on `Eggs` and taps `Undo` within 10 seconds
- **THEN** `Eggs` returns to the list unchanged

#### Scenario: Undo from another home
- **WHEN** the user removes an item, switches home and taps Undo
- **THEN** the toast reads `Return to the household where you removed the item to undo it.`

### Requirement: Quick quantity editor
Tapping a row's `N×` SHALL open a `Quantity` sheet with the item name, a numeric field, a clear button, `Cancel` and `Done`. While the text is invalid the footer SHALL read `Use a number from 1 to 99, or leave blank.` `Done` with an unchanged value SHALL write nothing.

#### Scenario: Concurrent change
- **WHEN** another device edits the need while the quantity sheet is open
- **THEN** the footer reads `This item changed. Reopen quantity to use the latest value.` and Done is disabled

### Requirement: Feedback after a save
After an add or edit, the app SHALL wait until the saved need is visible before giving feedback. A plain add that stays visible SHALL show no toast.

#### Scenario: Category move
- **WHEN** the user edits `Yogurt` from Dairy to Snacks
- **THEN** the toast reads `Yogurt moved to Snacks.`

#### Scenario: Hidden by filter
- **WHEN** Costco is selected and the user adds an item restricted to Publix
- **THEN** a notice reads `Saved to groceries. Current filters hide this item.` with `Show all`, which clears search, store and filters

### Requirement: Item editor
The editor SHALL be titled `Add item` or `Edit item` and offer the item name, `Quantity` (placeholder `Optional`), item notes for remembered items, `Temporary notes` (remembered) or `Notes` (one-time), `Urgent`, `Person`, `Category` and purchase rules. Save SHALL be enabled only with a non-empty name, valid quantity, valid person and available home. `Remove item` SHALL remove the need without confirmation and offer Undo.

#### Scenario: Store default
- **WHEN** Costco is selected and the user adds a new item
- **THEN** the editor's purchase rules start restricted to Costco, or `Any store` when no store is selected

#### Scenario: One-time toggle
- **WHEN** the user turns off `Remember this item` on a new item
- **THEN** the editor says `This item won’t be remembered in Catalog.`

### Requirement: Editor suggestions
While the user types the name of a new remembered item, the editor SHALL list up to 5 catalog matches, ordered exact, prefix, substring, then fuzzy (fuzzy requires at least 3 characters and similarity of at least 0.85). Suggestions SHALL respect the current store and filters and SHALL exclude archived items and items with duplicate active needs. Each SHALL show `On grocery list` or `In cart` when it applies. Typing SHALL write nothing; only choosing a suggestion acts.

#### Scenario: Typing changes nothing
- **WHEN** the user types `mil` and then cancels
- **THEN** no catalog item or need changes

### Requirement: Editor errors keep the draft
Editor save errors SHALL keep the draft and say what went wrong.

#### Scenario: Invalid quantity
- **WHEN** the user saves quantity `120`
- **THEN** the editor says `Enter a quantity from 1 to 99, or clear it.`

#### Scenario: Archived item
- **WHEN** the user saves a need whose catalog item was archived meanwhile
- **THEN** the editor says `This item is archived in Catalog. Restore it there before adding it again.`

#### Scenario: Category unavailable
- **WHEN** the chosen category was archived meanwhile
- **THEN** the editor says `This category is unavailable. Choose another category or Uncategorized.`

#### Scenario: Conflicting records
- **WHEN** the item has duplicate imported records
- **THEN** the editor says `This item has conflicting saved records. Your draft has been kept and nothing was changed.`

#### Scenario: Scope changed
- **WHEN** the home or item changed during the save
- **THEN** the editor says `The item or household changed. Your draft has been kept; close it and reopen the current item.`

### Requirement: Editor drafts survive dismissal
Editor values SHALL be saved per home and per need on every change and restored when that editor opens again, including after relaunch. `Cancel` and a completed save SHALL discard the draft; a swipe-dismiss SHALL keep it. While a save is in flight, the form, Cancel and swipe-dismiss SHALL be disabled, and after a completed write the editor SHALL accept no further writes and close.

#### Scenario: Relaunch keeps draft
- **WHEN** the user types a quantity, swipes the editor away, quits and relaunches, then reopens the same item
- **THEN** the typed quantity is still in the editor

### Requirement: Recently cleared
The Groceries toolbar SHALL offer `Recently cleared`. Before personal carts are set up it SHALL list the list's clear operations, newest first, each as `Restore cleared groceries` with a relative time, or `Nothing recently cleared`. With personal carts set up it SHALL open My purchases, where `Earlier cleared groceries` leads to the same list. Clear operations SHALL remain listed after a restore.

#### Scenario: Full restore
- **WHEN** the user restores an operation that cleared 3 unchanged groceries
- **THEN** the toast reads `Restored 3 items`

#### Scenario: Partial restore
- **WHEN** one of 3 cleared groceries was re-added since
- **THEN** the toast reads `Restored 2; skipped 1 with newer changes.`

#### Scenario: Nothing to restore
- **WHEN** the user restores an operation whose needs were all re-added since
- **THEN** a notice reads `Nothing restored. These groceries were already restored or have newer changes.`

### Requirement: One Groceries sheet at a time
Groceries SHALL present at most one sheet at a time. A request for the same kind of sheet SHALL replace it in place; a request for another kind SHALL wait until the current sheet has closed. A one-time editor requested from Add to Groceries SHALL open right after that sheet closes, before other queued sheets.

#### Scenario: Editor after Add sheet
- **WHEN** the user taps `Add One-Time Item` in Add to Groceries
- **THEN** the Add sheet closes and then the one-time editor opens
