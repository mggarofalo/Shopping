# grocery-list Specification

## Purpose

Covers the Groceries tab: what the shared list shows, its toolbar, category grouping, row content and row actions, list states, feedback after a save, and Recently cleared. The store picker, filters, search and list sharing are in `grocery-list-filters`. The item editor is in `grocery-item-editor`. Which items a purchase rule allows is in `store-eligibility`.

## Requirements

### Requirement: One shared list projected through store filters
The Groceries tab SHALL show the home's single shared grocery list: active needs of the selected home's list that are outstanding and not in the current shopper's cart. With personal carts set up, outstanding SHALL mean not yet fulfilled for this shopper, and only this shopper's cart entries SHALL be hidden. Before setup, needs with the legacy cart flag SHALL be hidden instead. Selecting a store SHALL filter this list and SHALL NOT create a store-owned list or trip.

#### Scenario: Another shopper's cart
- **WHEN** another shopper has `Milk` in their cart
- **THEN** `Milk` stays on my Groceries list with the note `In cart: Another shopper`

#### Scenario: My cart
- **WHEN** I move `Milk` to my cart
- **THEN** `Milk` leaves my Groceries list and appears in My cart

### Requirement: Groceries toolbar
The screen SHALL be titled `Groceries` and offer `Recently cleared`, `In cart (N)` and `Add item` (`shopping.addGrocery`). `In cart (N)` SHALL open My cart with personal carts set up and the `In cart` list before setup. N SHALL count only carted groceries that match the current store, search and filters.

#### Scenario: Cart count follows filters
- **WHEN** my cart holds `Milk` and `Bread`, and the search text is `milk`
- **THEN** the cart control reads `In cart (1)`

### Requirement: Add item from Groceries
`Add item` SHALL open Add to Groceries with the current store, search and filters. It SHALL be disabled when the selected home's list cannot be resolved.

#### Scenario: Add carries the current view
- **WHEN** Costco is selected and the user taps `Add item`
- **THEN** Add to Groceries opens limited by Costco and the current search and filters

### Requirement: Conditional toolbar controls
The toolbar SHALL show the category fill control of category-intelligence (`Suggest saved items for <category>`) under that spec's conditions, and `Share store list` (`shopping.grocery.shareStore`) only while a store is selected.

#### Scenario: No store selected
- **WHEN** no store is selected
- **THEN** `Share store list` is not shown

### Requirement: Grouping by category in Settings order
Groceries SHALL group rows by category: active categories in Settings order, then archived categories in the same order, then `Unavailable category` for needs whose category is not a valid category of the home, then `Uncategorized`. Empty groups SHALL be omitted. Within a group, Urgent needs SHALL come first, then rows SHALL sort by name, case-insensitively, then by UUID. Purchase rules SHALL NOT create groups. The `In cart` list SHALL group and sort the same way.

#### Scenario: Group order
- **WHEN** Settings orders categories Produce, Dairy, and Bakery is archived, and the list has items in all three plus one uncategorized item
- **THEN** the sections are Produce, Dairy, Bakery, Uncategorized

#### Scenario: Urgent first
- **WHEN** the Dairy section holds `Butter` (Normal) and `Yogurt` (Urgent)
- **THEN** `Yogurt` is listed before `Butter`

#### Scenario: Category from another home
- **WHEN** a grocery points to a category that is not a valid category of the selected home
- **THEN** it is listed under `Unavailable category` and the grocery is not changed

### Requirement: Row content
Each row SHALL show the name, which is the catalog item's current name for a remembered need and the need's title otherwise. It SHALL show the assigned person in parentheses after the name, the urgent symbol, the purchase-rule summary, `One-time` for one-time needs, the need's purchase notes (not the item's notes) and `N×` only when a quantity is set. Other shoppers' carts SHALL appear as cart-presence describes, without names.

#### Scenario: Assigned person
- **WHEN** `Milk` is assigned to Alex
- **THEN** the row reads `Milk (Alex)`, or `Milk (Alex (archived))` after Alex is archived, or `Milk (Person unavailable)` when the person is not valid in this home

#### Scenario: Catalog rename
- **WHEN** the catalog item behind a grocery is renamed from `Yoghurt` to `Yogurt`
- **THEN** the grocery row reads `Yogurt`

### Requirement: Row accessibility
The row's edit control (`shopping.grocery.row.<need id>`) SHALL be labelled `Edit <name>`. Its value SHALL join, in order, whichever apply: `Urgent`, `One-time`, `In cart`, the selected-store rule, the store summary, `Quantity N`, `For <person>`, the notes and the cart-presence text.

#### Scenario: Urgent assigned grocery
- **WHEN** an urgent `Milk` for Alex with quantity 2 may be bought anywhere and no store is selected
- **THEN** the value is `Urgent, Any store, Quantity 2, For Alex`

### Requirement: Selected-store row symbols
When a store is selected, each row SHALL show a symbol before its store summary: a closed padlock for `Only buy here` and an open padlock for `Can buy here`, with that title in the row's accessibility value. Without a selected store, rows SHALL show no symbol. Rows SHALL NOT repeat the rule as visible text.

#### Scenario: Selected-store symbol
- **WHEN** Costco is selected and `Paper towels` may only be bought at Costco
- **THEN** its row shows the closed padlock and VoiceOver reads `Only buy here`

### Requirement: Loading state
Groceries SHALL show `Loading groceries…` (`shopping.groceries.loading`) until the first read for the current home completes, including the first personal cart read.

#### Scenario: Launch
- **WHEN** the app opens an iCloud home and the cart has not been read
- **THEN** the list shows `Loading groceries…`, not an empty state

### Requirement: Failed state
Groceries SHALL show `Couldn’t load groceries` with `Try Again` (`shopping.groceries.loadFailed`) instead of rows when the selected list cannot be resolved or, with personal carts, no read has yet returned the household's outstanding needs. A failed read SHALL never be presented as an empty list.

#### Scenario: First cart read is incomplete
- **WHEN** the private cart can be read but the household's outstanding needs cannot, and no earlier read succeeded
- **THEN** the screen shows `Couldn’t load groceries` with `Try Again`

### Requirement: Failed list read
When a read of the list fails before any rows were shown for the current list, Groceries SHALL show the failed state and raise an alert titled `Couldn’t load groceries` with the error's description. When rows were shown, Groceries SHALL keep them and show `Showing the last list that loaded` (`shopping.groceries.staleNotice`) with the error's description and `Try Again`.

#### Scenario: First read fails
- **WHEN** the first read of the list fails
- **THEN** the screen shows `Couldn’t load groceries` and an alert appears

#### Scenario: Duplicate record arrives
- **WHEN** an import leaves two groceries with the same ID while the list is on screen
- **THEN** the other groceries stay listed and no alert appears

#### Scenario: Later read fails
- **WHEN** the list loaded and a later read of it fails
- **THEN** the earlier rows stay and the stale notice shows the error with `Try Again`

### Requirement: Stale list notice
With personal carts, when a complete read succeeded earlier and a later cart or household read fails or is partial, Groceries SHALL keep the last rows and show `Showing the last list that loaded` (`shopping.groceries.staleNotice`) with the read's message and `Try Again` (`shopping.groceries.staleNotice.retry`), below the store and filter controls.

#### Scenario: Later read fails
- **WHEN** the list loaded and a later household read fails
- **THEN** the earlier rows stay and the notice offers `Try Again`

### Requirement: Empty states
When a completed read shows no rows, Groceries SHALL distinguish an empty list from a filtered one. With no outstanding grocery outside my cart it SHALL show `Your grocery list`, `Add an item to get started.` and `Add item`. Otherwise it SHALL show `No matching groceries`, the filtered hint and `Reset filters`. The state SHALL carry the identifier `shopping.emptyState`.

#### Scenario: Empty list
- **WHEN** nothing is outstanding
- **THEN** the screen shows `Your grocery list` and `Add item`, even if a store is selected

#### Scenario: Filters hide everything
- **WHEN** the list has items but `Urgent only` matches none
- **THEN** the screen shows `No matching groceries` and `Reset filters`

### Requirement: Move a row to the cart
Tapping a row SHALL open its editor. The trailing swipe SHALL offer `In cart` (`shopping.checklist.cart.<need id>`) first and `Remove` second, and a full swipe SHALL perform `In cart`. A successful move SHALL show `<name> moved to In cart.` and play a light haptic. Repeated taps while the change is pending SHALL be ignored.

#### Scenario: Full swipe
- **WHEN** the user full-swipes `Eggs`
- **THEN** `Eggs` moves to my cart and the toast reads `Eggs moved to In cart.`

#### Scenario: Several moves
- **WHEN** the user moves three groceries to the cart in quick succession
- **THEN** one toast reads `3 items moved to In cart.`

#### Scenario: Move fails
- **WHEN** the cart change cannot be saved
- **THEN** an alert titled `Couldn’t move to In cart` appears

### Requirement: Row actions for VoiceOver and the cart list
VoiceOver SHALL offer the row actions `In cart <name>` and `Remove <name>`. Rows in the `In cart` list SHALL offer `Remove from cart` in place of `In cart`.

#### Scenario: Row in the cart list
- **WHEN** the user swipes a row in `In cart`
- **THEN** the actions are `Remove from cart` and `Remove`

### Requirement: Remove a row and undo
`Remove` (`shopping.checklist.remove.<need id>`) SHALL remove the grocery without confirmation, play a warning haptic and show `Item removed` with `Undo` (`shopping.grocery.undoRemove`) for 10 seconds. Each removal SHALL keep its own `Undo`. A failed removal SHALL raise `Couldn’t remove item`. `Undo` SHALL restore the grocery only if it was not changed or replaced since, then report the result ("Undo reports its result").

#### Scenario: Swipe remove and undo
- **WHEN** the user swipes `Remove` on `Eggs` and taps `Undo` within 10 seconds
- **THEN** `Eggs` returns to the list unchanged and the toast reads `Restored 1 item`

#### Scenario: Home switch
- **WHEN** the user removes an item and switches home
- **THEN** the toast and its `Undo` are discarded, and the removal can still be restored from that home's cleared history

#### Scenario: Undo fails
- **WHEN** the user taps `Undo` and the restore throws
- **THEN** the alert `Couldn’t undo remove` appears and the toast with `Undo` stays

#### Scenario: Undo after a re-add
- **WHEN** the user removes `Milk`, adds `Milk` again and taps `Undo`
- **THEN** the `Item removed` toast closes, nothing is restored and the toast reads `Nothing restored. These groceries were already restored or have newer changes.`

### Requirement: Undo failure keeps the toast
Undo SHALL restore off the main actor, ignore further taps on the same `Undo` while it runs, and close the toast only after the restore returns. If it throws, an alert titled `Couldn’t undo remove` SHALL show the error's description and the `Item removed` toast SHALL stay. A refused or failed `Undo` SHALL play no haptic.

#### Scenario: Undo failure keeps the toast
- **WHEN** the user taps `Undo` and the restore throws
- **THEN** the alert `Couldn’t undo remove` appears and the toast stays

#### Scenario: Undo while the writer is busy
- **WHEN** the user taps `Undo` while sync holds the persistence writer
- **THEN** the screen stays responsive and the toast closes once the restore finishes

### Requirement: Quick quantity editor
Tapping a row's `N×` (`shopping.checklist.quantity.edit.<need id>`, labelled `Edit quantity for <name>`) SHALL open a `Quantity` sheet with the item name (`shopping.quantity.itemName`), a numeric field (placeholder `Optional`, `shopping.quantity.input`), `Clear quantity` (`shopping.quantity.clear`), `Cancel` (`shopping.quantity.cancel`) and `Done` (`shopping.quantity.save`).

#### Scenario: Concurrent change
- **WHEN** another device edits the need while the quantity sheet is open
- **THEN** the footer reads `This item changed. Reopen quantity to use the latest value.` and `Done` is disabled

#### Scenario: Clear quantity
- **WHEN** the user clears the field and taps `Done`
- **THEN** the row no longer shows a quantity

#### Scenario: Grocery leaves the list while its quantity sheet is open
- **WHEN** another shopper removes `Eggs` while its quantity sheet is open
- **THEN** the sheet stays open, the footer reads `This item changed. Reopen quantity to use the latest value.` and `Done` is disabled

#### Scenario: In cart filter changes while its quantity sheet is open
- **WHEN** a quantity sheet is open in In cart and the grocery stops matching In cart's filters, or In cart's list read fails
- **THEN** the footer does not say the item changed and `Done` stays enabled

### Requirement: Quick quantity waits for its write
`Done` SHALL be disabled while a quantity write for that grocery is pending. A row without a quantity SHALL have no quantity control.

#### Scenario: Quick quantity waits for its write
- **WHEN** a quantity write for `Eggs` is still saving and the user reopens its quantity sheet
- **THEN** `Done` is disabled until the write finishes

### Requirement: Quick quantity validation and saving
Text that grocery-needs' quantity rule rejects SHALL show `Use a number from 1 to 99, or leave blank.` and disable `Done`. `Done` with a blank field SHALL clear the quantity, and with an unchanged value SHALL write nothing. A failed write SHALL raise an alert titled `Couldn’t change quantity`.

#### Scenario: Out of range
- **WHEN** the field holds `100`
- **THEN** the range message appears and `Done` is disabled

### Requirement: Feedback after a save
After an add or edit, the app SHALL wait until the editor or Add sheet has closed, the saved need is visible and a list read requested after that has published, and SHALL decide whether current filters hide the need from that read. A plain add or edit that stays visible SHALL show no toast. A failed read or a home or list change SHALL drop the feedback.

#### Scenario: Category move
- **WHEN** the user edits `Yogurt` from Dairy to Snacks
- **THEN** the toast reads `Yogurt moved to Snacks.`

#### Scenario: Moved to no category
- **WHEN** an edit moves a grocery to no category, or to a category that is no longer active
- **THEN** the toast reads `<name> moved to Uncategorized.`

#### Scenario: Hidden by filters
- **WHEN** `Urgent only` is on and the user adds a Normal one-time item
- **THEN** a notice reads `Saved to groceries. Current filters hide this item.` with `Show all` (`shopping.grocery.showAll`)

#### Scenario: Moved and hidden
- **WHEN** an edit changes the category and the current filters now hide the grocery
- **THEN** the notice reads `<name> moved to <category>. Current filters hide this item.` with `Show all`

#### Scenario: Decided from the new read
- **WHEN** Costco is selected, the user edits `Milk` to be bought only at Publix, and the saved change reaches the screen before the next list read finishes
- **THEN** no feedback appears until that read publishes, and the notice then says `Current filters hide this item`

### Requirement: Open a grocery from elsewhere
When another screen or sheet asks to show an existing grocery, the app SHALL switch to the Groceries tab and open that need's editor. If the need is not yet visible to the screen, the request SHALL wait until it is. A home change SHALL drop the request.

#### Scenario: Already on the list
- **WHEN** the user chooses an item in Add to Groceries that is already on the list
- **THEN** the Add sheet closes and the existing grocery's editor opens

### Requirement: The list follows data changes
Groceries SHALL update without a manual refresh when groceries, catalog items, stores or categories change, whether the change was made here or arrived from another device. A burst of changes SHALL NOT prevent the list from showing results.

#### Scenario: Imported grocery
- **WHEN** a grocery added on another device is imported while Groceries is open
- **THEN** it appears in its category

### Requirement: Recently cleared
`Recently cleared` SHALL list the list's clear operations, from removals and legacy checkouts, newest first, each as `Restore cleared groceries` with a relative time (`shopping.recovery.restore.<operation id>`), or show `Nothing recently cleared`. Operations SHALL remain listed after a restore and after relaunch.

#### Scenario: Nothing cleared
- **WHEN** no grocery was ever removed or cleared from this list
- **THEN** the screen shows `Nothing recently cleared`

#### Scenario: After relaunch
- **WHEN** the user removes a grocery, quits and relaunches the app
- **THEN** the removal is still listed and can be restored

### Requirement: Cleared history with personal carts
With personal carts set up, the `Recently cleared` control SHALL open My purchases instead, which links to the cleared list under purchase-history's Earlier cleared groceries link rule, including for rows removed after setup.

#### Scenario: Earlier history
- **WHEN** the list was cleared before personal carts were set up, or a row was removed after
- **THEN** My purchases links `Earlier cleared groceries`

### Requirement: Restore from Recently cleared
Tapping an operation SHALL restore its groceries that were not changed or replaced since, and report the result. The skipped count SHALL be the number of groceries the operation cleared minus the number restored. The row SHALL be disabled while its restore runs.

#### Scenario: Full restore
- **WHEN** the user restores an operation that cleared 3 unchanged groceries
- **THEN** the toast reads `Restored 3 items`, or `Restored 1 item` for one

#### Scenario: Partial restore
- **WHEN** one of 3 cleared groceries was re-added since
- **THEN** the toast reads `Restored 2; skipped 1 with newer changes.`

#### Scenario: Checkout that skipped some at confirm
- **WHEN** a Clear carted captured 3 groceries, cleared 2, and the user restores it with nothing changed
- **THEN** the toast reads `Restored 2 items`

#### Scenario: Nothing to restore
- **WHEN** the user restores an operation a second time
- **THEN** a notice reads `Nothing restored. These groceries were already restored or have newer changes.`

### Requirement: Restore failures
A failed restore, including an unreadable snapshot, SHALL raise an alert titled `Couldn’t restore groceries`; when the list is not loaded its text SHALL be `This household is not available yet. Try again when loading finishes.` A restore whose home or list changed before it finished SHALL show no result.

#### Scenario: Restore failures
- **WHEN** the user taps an operation before the list has loaded
- **THEN** an alert `Couldn’t restore groceries` says `This household is not available yet. Try again when loading finishes.`

### Requirement: One Groceries sheet at a time
The Add, editor, filters, share, category-fill, store picker and quantity sheets SHALL be presented one at a time. A request for the same kind of sheet SHALL replace it in place; a request for another kind SHALL wait until the current sheet has closed. A one-time editor requested from Add to Groceries SHALL open right after that sheet closes, before other queued sheets. Only the latest waiting request SHALL be kept; an earlier waiting request SHALL be dropped.

#### Scenario: Editor after Add sheet
- **WHEN** the user taps `Add One-Time Item` in Add to Groceries
- **THEN** the Add sheet closes and then the one-time editor opens

#### Scenario: Editor waits for the quantity sheet
- **WHEN** the quantity sheet for `Eggs` is open and Catalog's `View` asks Groceries to show `Milk`
- **THEN** the quantity sheet stays open, and `Milk`'s editor opens after it closes

#### Scenario: Share waits for the store picker
- **WHEN** a store share is waiting for a read and the user opens the store picker before the read publishes
- **THEN** the picker stays open, and the share opens after it closes

#### Scenario: Picking another store drops a waiting share
- **WHEN** a store share is waiting behind the store picker and the user picks another store
- **THEN** the picker closes and the share for the previous store does not open

### Requirement: Undo reports its result
After `Undo` restores, the app SHALL show `Restored 1 item`, or when nothing was restored `Nothing restored. These groceries were already restored or have newer changes.`, the same notice as Recently cleared.

#### Scenario: Nothing to restore
- **WHEN** the removed grocery was already restored from Recently cleared and the user taps `Undo`
- **THEN** the toast reads `Nothing restored. These groceries were already restored or have newer changes.`

### Requirement: Undo while the list is unresolved
When the selected home's list cannot be resolved, `Undo` SHALL restore nothing, keep the `Item removed` toast and show `The list isn’t ready yet. Try Undo again in a moment.`

#### Scenario: List not resolved
- **WHEN** the user taps `Undo` while the selected home's list is not resolved
- **THEN** nothing is restored, the `Item removed` toast stays and the app says `The list isn’t ready yet. Try Undo again in a moment.`

### Requirement: Filtered empty-state hint
With a store selected the filtered hint SHALL read `Clear the selected store, or try another store, search, or filters. Your shared grocery list is unchanged.`; with none selected it SHALL read `Try another search or filters. Your shared grocery list is unchanged.` It SHALL NOT name an `All` control.

#### Scenario: Store selected
- **WHEN** Costco is selected and no outstanding grocery can be bought there
- **THEN** the hint begins `Clear the selected store`

#### Scenario: No store selected
- **WHEN** no store is selected and the search matches nothing
- **THEN** the hint reads `Try another search or filters. Your shared grocery list is unchanged.`

### Requirement: Groceries toasts are announced once
Groceries SHALL NOT post its own accessibility announcement for a message it shows as a toast; the toast system's announcement (app-shell, "Toast accessibility") SHALL be the only one.

#### Scenario: Category move
- **WHEN** VoiceOver is on and the user saves `Milk` into another category
- **THEN** VoiceOver announces `Milk moved to Dairy.` once

#### Scenario: Category move under filters
- **WHEN** the moved item is hidden by the current filters
- **THEN** VoiceOver announces only the toast's message, `Milk moved to Dairy. Current filters hide this item.`
