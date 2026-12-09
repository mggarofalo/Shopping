# grocery-item-editor Specification

## Purpose

Covers the grocery item editor sheet (`Add item` and `Edit item`): how it opens, its fields, when it can save, catalog suggestions, remembering a one-time item, its error messages, removal and how it keys and restores drafts. Draft scope, lifetime and the device-local rule are in `editor-drafts`. The data rules each save follows are in `grocery-needs`.

## Requirements

### Requirement: Open the editor
The editor SHALL open as `Edit item` for an existing grocery, filled with its current values. It SHALL open as `Add item` only from `Add One-Time Item` in Add to Groceries, with `Remember this item` off, the Add search text as the name, the person chosen under `For`, and the name field focused.

#### Scenario: One-time from search
- **WHEN** the user searches `candles` in Add to Groceries and taps `Add One-Time Item`
- **THEN** `Add item` opens with the name `candles` and `Remember this item` off

### Requirement: Editor fields
The editor SHALL offer, in order: `Item name`, `Quantity` (placeholder `Optional`), the item's kind, notes, `Urgent`, `Person`, `Category` and `Where to buy`. A keyboard `Done` button (`shopping.grocery.keyboardDone`) SHALL dismiss the keyboard.

#### Scenario: Quantity placement
- **WHEN** the user opens the editor
- **THEN** `Quantity` follows the item name

### Requirement: Item kind and notes
An existing grocery SHALL show `Remembered item` or `One-time item`; a new item SHALL show the `Remember this item` switch (`shopping.grocery.remembered`). A remembered item SHALL offer `Item notes` (`Saved for future needs`) and `Temporary notes` (`Only for this need`). A one-time item SHALL offer only `Notes` (`Notes for this one-time need`) and say `This item won’t be remembered in Catalog.`

#### Scenario: Remembered grocery
- **WHEN** the user opens a remembered grocery
- **THEN** the editor shows `Remembered item`, `Item notes` and `Temporary notes`

#### Scenario: One-time grocery
- **WHEN** the user opens a one-time grocery
- **THEN** the editor shows `One-time item`, `Notes` and `This item won’t be remembered in Catalog.`, and no `Item notes`

### Requirement: New item purchase rules
A new item's purchase rules SHALL start restricted to the store selected on Groceries when Add was opened, or `Any store` when none was selected. A category or store created from the editor SHALL be selected in the editor, and a created store SHALL be added to the purchase rules.

#### Scenario: Store default
- **WHEN** Costco is selected and the user adds a one-time item
- **THEN** its purchase rules start restricted to Costco

#### Scenario: Existing rules kept
- **WHEN** Costco is selected and the user opens a grocery restricted to Publix
- **THEN** the editor shows Publix, not Costco

### Requirement: Category and person choices
`Category` SHALL offer `Uncategorized`, the active categories, `Add category` and, except under `Use existing`, the `Suggest` control of category-intelligence; a grocery already in an archived category SHALL show it as `<name> · Archived`. `Person` SHALL offer `No person` and the active people.

#### Scenario: Assignee archived meanwhile
- **WHEN** the person chosen for a new item is archived while the editor is open
- **THEN** the editor shows the unavailable message and `Save` is disabled

#### Scenario: Keep an archived assignee
- **WHEN** the user edits a grocery whose assignee was archived
- **THEN** the person stays selected as `<name> (archived)` and `Save` is enabled

### Requirement: Person picker labels
Any archived person shown in the picker SHALL read `<name> (archived)` and a missing one `Person unavailable`; only the grocery's current archived person SHALL remain choosable. Any other archived or missing choice SHALL show `This person is no longer available. Choose another person or No person.` and block saving.

#### Scenario: Person picker labels
- **WHEN** the grocery's person was deleted on another device
- **THEN** the picker shows `Person unavailable` and Save is disabled

### Requirement: Save enablement
`Save` (`shopping.grocery.save`) SHALL be enabled only when the name is not blank (under `Use existing`, when an item is chosen instead), the quantity field passes grocery-needs' Quantity field rule, the person choice is valid, and the home, list and grocery the editor opened for are still current, including the grocery's kind when a restored draft recorded it.

#### Scenario: Blank name
- **WHEN** the name holds only spaces
- **THEN** `Save` is disabled

#### Scenario: Invalid quantity
- **WHEN** the quantity field holds `120`
- **THEN** the footer shows the range message and `Save` is disabled

### Requirement: Draft for a grocery whose kind changed
A restored draft whose kind no longer matches the grocery SHALL leave the editor unavailable with `This item or household is no longer available. Your draft has been kept; close it and try again.`

#### Scenario: Draft for a grocery whose kind changed
- **WHEN** a restored draft was for a one-time grocery that has since been remembered on another device
- **THEN** the editor says `This item or household is no longer available. Your draft has been kept; close it and try again.` and Save is disabled

### Requirement: Grocery or home no longer available
When the editor's home, list or grocery stops being current, the editor SHALL show `This item or household is no longer available. Your draft has been kept; close it and try again.` and disable `Save` and `Remove item`.

#### Scenario: Removed on another device
- **WHEN** another device removes the grocery while its editor is open
- **THEN** the message appears and nothing can be saved

### Requirement: One write at a time
While a save, removal or suggestion is being written, the form, `Cancel` and swipe-dismiss SHALL be disabled, and a save SHALL show the progress label `Saving item`. After a write commits, the editor SHALL accept no further writes and close, even if the home changed during the write. A committed save or `Remember` SHALL play a success haptic while its home is still selected. `Remove item` from the editor SHALL play no haptic, unlike a row's `Remove`.

#### Scenario: Double tap
- **WHEN** the user taps `Save` twice quickly on a new item
- **THEN** one grocery is created

### Requirement: Save replaces the grocery's values
Saving an existing grocery SHALL write every value shown in the editor over the grocery's current values, including changes made elsewhere after the editor opened.

#### Scenario: Notes changed elsewhere
- **WHEN** another device changes the notes while the editor is open and the user saves a new quantity
- **THEN** the editor's notes and quantity are both written

### Requirement: Catalog suggestions
For a new item with `Remember this item` on, the editor SHALL list under `Suggestions` up to 5 catalog matches for the typed name, ordered exact, prefix, substring, then fuzzy. A fuzzy match SHALL need at least 3 characters and a similarity of at least 0.85. Matching SHALL ignore case, diacritics and extra spaces. Typing SHALL write nothing.

#### Scenario: Typing changes nothing
- **WHEN** the user types `mil` and then cancels
- **THEN** no catalog item or need changes

### Requirement: Suggestion eligibility
Suggestions SHALL pass the store, include, exclude, category, search and `Urgent only` settings Groceries had when Add was opened, and SHALL exclude archived items and items with more than one active grocery.

#### Scenario: Store limits suggestions
- **WHEN** Costco was selected and a matching item is restricted to Publix
- **THEN** it is not suggested

### Requirement: Suggestion rows
Each suggestion SHALL show its name, `<category> · <store summary>` (where `<category>` is `Uncategorized` when the item has none and `Unavailable category` when its category is not valid in this home), and `On grocery list` or `In cart` when it applies. It SHALL be labelled `Need again <name>` with no active grocery (`shopping.grocery.suggestion.<item id>`) and `Edit current <name>` otherwise (`shopping.grocery.activeMatch.<need id>`).

#### Scenario: Item already needed
- **WHEN** a suggested item is on the list
- **THEN** its row reads `On grocery list` and is labelled `Edit current <name>`

### Requirement: Suggestions footer
The footer SHALL read `Showing saved items available for <store>. Clear the store on Groceries to reuse other Catalog items.` when a store was selected, and `Choosing a suggestion is explicit. Typing does not change your Catalog or grocery list.` otherwise.

#### Scenario: No store
- **WHEN** no store was selected
- **THEN** the footer says choosing a suggestion is explicit

#### Scenario: Store selected
- **WHEN** the editor opened with Costco selected
- **THEN** the footer reads `Showing saved items available for Costco. Clear the store on Groceries to reuse other Catalog items.`

### Requirement: Choose a suggestion
Choosing a suggestion with no active grocery SHALL add that catalog item with its saved details, its item notes as temporary notes, urgency `Normal`, no quantity and the person chosen in the editor, discarding the typed name, quantity, notes and urgency, and close the editor. Choosing one that has an active grocery SHALL discard the draft and open that grocery's editor without changing it.

#### Scenario: Saved item reused
- **WHEN** the user types `cafe` and chooses `Café au lait`
- **THEN** a grocery for the saved item is added and the item's name and details are unchanged

#### Scenario: Existing grocery
- **WHEN** the user chooses a suggestion marked `On grocery list`
- **THEN** the editor for that grocery opens and no second grocery is created

### Requirement: Need again from a suggestion
A suggestion marked `In cart` SHALL also offer `Need again <name>` (`shopping.grocery.needAgain.<item id>`). With personal carts it SHALL remove the grocery from my cart, leaving its values unchanged. Before setup it SHALL clear the cart flag, set urgency to `Normal` and set the person to the editor's choice.

#### Scenario: Return to the list
- **WHEN** the user taps `Need again Blueberries` while `Blueberries` is in my cart
- **THEN** the same grocery returns to the list and the editor closes

### Requirement: Remember a one-time item
Editing a one-time grocery SHALL offer `Remember this item` (`shopping.grocery.promotion.start`) with the footer `Review Catalog details before saving. Nothing changes until you tap Remember.` It SHALL open a section with `Create new`, `Use existing` and `Keep as one-time`, and rename `Save` to `Remember`.

#### Scenario: Back out
- **WHEN** the user taps `Keep as one-time`
- **THEN** the editor returns to one-time editing and nothing is saved

### Requirement: Remember as a new item
With `Create new`, the section SHALL say `The item name, category, and purchase rules in this editor will become a new Catalog item. Notes, quantity, and urgency stay with this item.` and the editor SHALL show `Item notes`.

#### Scenario: Create new
- **WHEN** the user chooses `Create new` and taps `Remember`
- **THEN** a catalog item is created and the same grocery becomes remembered

### Requirement: Choose an existing item
With `Use existing`, the editor SHALL offer `Search Catalog` over active items, each with `<category> · <store summary>`, or `No active Catalog items match your search.` `Remember` SHALL be disabled until an item is chosen.

#### Scenario: Nothing chosen
- **WHEN** no item is chosen
- **THEN** `Remember` is disabled

### Requirement: Remember as an existing item
With `Use existing`, name, category and purchase rules SHALL give way to the chosen item's name, or `Choose an item from Catalog`, and `The selected item’s name and saved Catalog details are read-only.` The chosen item SHALL show under `Saved Catalog details` with `These saved details won’t be changed.`

#### Scenario: Link existing
- **WHEN** the user links one-time `milk` to the saved `Milk` and taps `Remember`
- **THEN** the grocery takes `Milk`'s name and rules and `Milk` is unchanged in Catalog

#### Scenario: Item already on the list
- **WHEN** the chosen item already has an active grocery
- **THEN** the editor says `That Catalog item is already on the current list. Both items were kept; you can view the existing item or choose another Catalog item.` and offers `View existing item`

### Requirement: Catalog name collision
When a save would give a catalog item the same name as another item, the editor SHALL show the collision message ("Collision message names what is shown") and offer `Create distinct item` (`shopping.grocery.createDistinct`). While remembering a one-time item it SHALL also offer `Use existing <name>` for each active match. Changing the name SHALL clear the message.

#### Scenario: Create distinct
- **WHEN** the user taps `Create distinct item`
- **THEN** a second catalog item with that name is created

#### Scenario: Use the match
- **WHEN** a promotion collides with `Milk` and the user taps `Use existing Milk`
- **THEN** the editor switches to `Use existing` with `Milk` chosen

### Requirement: Editor errors keep the draft
A failed save, suggestion or removal SHALL keep the editor open with the draft and show a message for its cause. This is the complete list of the editor's messages; the rules that produce them are in grocery-needs.

#### Scenario: Quantity out of range
- **WHEN** a save is rejected for its quantity
- **THEN** the editor says `Enter a quantity from 1 to 99, or clear it.`

#### Scenario: Blank name
- **WHEN** a save is rejected for a blank name
- **THEN** the editor says `Enter an item name.`

#### Scenario: Store unavailable
- **WHEN** a remembered item's chosen store was deleted, or has conflicting records, at save time
- **THEN** the editor says `A selected store is unavailable. Choose an active store or Any store and try again.`

#### Scenario: One-time store unavailable
- **WHEN** a one-time grocery's chosen store was deleted, or the user changed its stores to only archived ones with `Any store` off, at save time
- **THEN** the editor says `A selected store is unavailable. Choose an active store or Any store and try again.`

#### Scenario: Category unavailable
- **WHEN** the chosen category is archived before the save commits
- **THEN** the editor says `This category is unavailable. Choose another category or Uncategorized.`

#### Scenario: Item archived
- **WHEN** the catalog item chosen under `Use existing` was archived before `Remember` commits
- **THEN** the editor says `This item is archived in Catalog. Restore it there before adding it again.`

#### Scenario: Saving a grocery whose item is archived
- **WHEN** the user edits and saves a remembered grocery whose catalog item was archived meanwhile
- **THEN** the save succeeds (grocery-needs)

#### Scenario: Conflicting records
- **WHEN** the item or grocery has duplicate or invalid saved records
- **THEN** the editor says `This item has conflicting saved records. Your draft has been kept and nothing was changed.`

#### Scenario: Scope changed
- **WHEN** the home, list, item or grocery changed during the write
- **THEN** the editor says `The item or household changed. Your draft has been kept; close it and reopen the current item.`

#### Scenario: Other command error
- **WHEN** any other grocery command error occurs
- **THEN** the editor says `The item could not be saved. Your draft has been kept; try again.`

### Requirement: Remove from the editor
`Remove item` (`shopping.grocery.remove`) SHALL remove the grocery without confirmation, close the editor and show `Item removed` with `Undo`.

#### Scenario: Remove and undo
- **WHEN** the user taps `Remove item` and then `Undo`
- **THEN** the grocery returns

### Requirement: Cancel discards
`Cancel` (`shopping.grocery.cancel`) SHALL close the editor, discard the draft and change nothing.

#### Scenario: Cancel an edit
- **WHEN** the user changes the notes and taps `Cancel`, then reopens the grocery
- **THEN** the saved notes are shown

### Requirement: Draft restore
The grocery editor SHALL keep one draft per grocery and one shared draft for all new items, saved as values change; where drafts are kept, when they end and when a draft is discarded as stale are in `editor-drafts`. Opening an editor with a draft that started from the same values SHALL restore it. Invalid quantity text SHALL be restored as the last valid quantity. A promotion SHALL be restored only if the grocery is still one-time.

#### Scenario: Prefill wins over a swiped-away new item
- **WHEN** the user swipes away a new item named `Balloons`, then taps `Add One-Time Item` for `candles`
- **THEN** the editor opens with `candles`

### Requirement: Collision message names what is shown
The message SHALL read `A remembered item already has this name. ` followed by `Choose an existing match above or explicitly create a distinct item.` when a colliding item is among the Suggestions, `Use an existing item below or explicitly create a distinct item.` when `Use existing <name>` is offered, and `Change the name or explicitly create a distinct item.` otherwise.

#### Scenario: Rename an existing grocery
- **WHEN** the user renames grocery `Oat milk` to `Milk`, which another catalog item already has
- **THEN** the editor says `A remembered item already has this name. Change the name or explicitly create a distinct item.`

#### Scenario: Promotion collides
- **WHEN** remembering a one-time `milk` collides with active `Milk`
- **THEN** the editor says `A remembered item already has this name. Use an existing item below or explicitly create a distinct item.` above `Use existing Milk`

#### Scenario: Archived match
- **WHEN** a new item's name matches only an archived catalog item
- **THEN** the editor says `A remembered item already has this name. Change the name or explicitly create a distinct item.`
