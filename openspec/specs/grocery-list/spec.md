# grocery-list Specification

## Purpose

Covers the iPhone's main screen: the Home's one shared grocery list, how it is grouped, what a row shows, and how items are added and changed. Which items a store view shows is in `store-views`. Carting and checkout are in `cart-and-checkout`. Speed budgets are in `responsiveness`.

## Requirements

### Requirement: One shared list
The app SHALL show the Home's single grocery list: every listed item that is not in my cart. Every member of the Home SHALL see the same listed items. Selecting a store SHALL filter this list and SHALL NOT create a separate list or trip for that store.

#### Scenario: Another member adds an item
- **WHEN** Alex adds `Milk` on their phone and both phones are online
- **THEN** `Milk` appears on my list without my doing anything other than opening or refreshing the app

#### Scenario: Selecting a store changes nothing for others
- **WHEN** I select `Costco` on my phone
- **THEN** Alex's list on their phone is unchanged

### Requirement: Grouping by category
The list SHALL be grouped by category, with categories in the order set in Settings and items with no category under `Uncategorized`, which SHALL come last. Within a category, Urgent items SHALL come before Normal items, and items of the same urgency SHALL be in name order. Purchase rules and stores SHALL NOT be used as grouping keys.

#### Scenario: Category order
- **WHEN** Settings orders categories `Produce`, `Dairy` and the list holds `Butter` (Dairy) and `Apples` (Produce)
- **THEN** the `Produce` section with `Apples` is shown above the `Dairy` section with `Butter`

#### Scenario: Urgent first
- **WHEN** the Dairy section holds `Butter` (Normal) and `Yogurt` (Urgent)
- **THEN** `Yogurt` is listed before `Butter`

#### Scenario: Uncategorized last
- **WHEN** the list holds `Tape` with no category and `Apples` (Produce)
- **THEN** the `Uncategorized` section with `Tape` is shown below the `Produce` section

#### Scenario: Name order
- **WHEN** the Dairy section holds `Milk` and `Butter`, both Normal
- **THEN** `Butter` is listed before `Milk`

### Requirement: Row content
A row SHALL show the item's name, its quantity when one is set, its note for this listing when one is set, the assigned person when one is set, an Urgent marking when it is Urgent, a one-time marking when the item is one-time, and a store summary as defined in `store-views`. A row SHALL NOT show the words `Only buy here`, `Can buy here` or `Needs store`.

#### Scenario: Full row
- **WHEN** `Milk` is listed with quantity 2, note `whole`, person `Sam`, Urgent, and no store restriction
- **THEN** its row shows `Milk`, the quantity 2, `whole`, `Sam`, an Urgent marking and `Any store`

#### Scenario: Bare row
- **WHEN** `Bread` is listed with no quantity, note or person
- **THEN** its row shows `Bread` and its store summary and nothing else

#### Scenario: One-time row
- **WHEN** `Birthday candles` is listed as a one-time item
- **THEN** its row carries a one-time marking that `Bread`, a catalog item, does not

### Requirement: Add from the list
The list SHALL carry an add field that is always present. Typing in it SHALL show matching catalog items. Pressing Return on a name that matches no catalog item SHALL create a catalog item with that name under `Uncategorized` with `Any store` and list it. The field SHALL keep focus after each add so that several items can be entered in a row. Return SHALL empty the field before the next key is taken, so that names typed straight through Return, however fast, are each added whole.

#### Scenario: New item
- **WHEN** I type `Oat milk`, which is not in the catalog, and press Return
- **THEN** `Oat milk` is on the list under `Uncategorized` with `Any store`, the field is empty and the keyboard is still up

#### Scenario: Several in a row
- **WHEN** I type `Eggs`, press Return, type `Flour` and press Return
- **THEN** both are on the list and no sheet or other screen was presented

#### Scenario: Typed without a pause
- **WHEN** a hardware keyboard sends `Oat milk`, Return, `Flour`, Return faster than the screen redraws
- **THEN** `Oat milk` and `Flour` are each on the list and no row holds both names

### Requirement: Category and store while adding
While adding, once something is typed, the app SHALL offer an optional way to set the new item's category and stores without leaving the list. Skipping it SHALL leave the item under `Uncategorized` with `Any store`. While the typed name is a catalog item's, ignoring case and surrounding spaces, and the item is not marked one-time, the category and store controls SHALL NOT be offered, because that add lists the catalog item with its saved category and stores.

#### Scenario: Category chosen while adding
- **WHEN** I type `Kale`, choose category `Produce` and press Return
- **THEN** `Kale` is listed under `Produce` and its catalog item has category `Produce`

#### Scenario: Name of a catalog item
- **WHEN** `Butter` is in the catalog under `Dairy` and I type `butter`
- **THEN** the add bar offers no category or store control, and Return lists `Butter` under `Dairy`

#### Scenario: Name that only starts like a catalog item's
- **WHEN** `Butter` is in the catalog and I type `Butter beans`, which is not
- **THEN** the add bar offers the category and store controls

### Requirement: Adding an existing catalog item
Choosing a catalog match, or pressing Return on a name that matches a catalog item ignoring case and surrounding spaces, SHALL list that item with its saved category and purchase rules and SHALL NOT create a second catalog item. An item SHALL be on the list at most once; adding one that is already listed SHALL leave the list unchanged.

#### Scenario: Saved rules reused
- **WHEN** `Paper towels` is in the catalog restricted to `Costco`, and I add `paper towels`
- **THEN** one `Paper towels` row is listed with the store summary `Costco`

#### Scenario: Already listed
- **WHEN** `Milk` is on the list and I add `Milk` again
- **THEN** the list still holds exactly one `Milk` row, with its quantity and note unchanged

### Requirement: Listing details are fresh each time
Quantity, the listing note, Normal or Urgent, and the assigned person SHALL belong to the current listing only. Listing an item again SHALL start with no quantity, no listing note, Normal and no person, whatever the previous listing held.

#### Scenario: Urgency is not remembered
- **WHEN** `Milk` is listed as Urgent with quantity 3, is checked out, and is added again
- **THEN** the new `Milk` row is Normal with no quantity

### Requirement: Edit a listed item
The shopper SHALL be able to change a listed item's quantity, listing note, urgency and person, and its item's category and stores, in one editor opened from the list, and to remove it from the list. Quantity SHALL be blank or a whole number from 1 to 99; other input SHALL be refused without clearing the existing quantity. A category or stores set there SHALL be the item's from then on, as if set in the catalog. Removing an item from the list SHALL keep its catalog item.

#### Scenario: Invalid quantity
- **WHEN** `Milk` has quantity 2 and I enter `0`
- **THEN** the entry is refused and `Milk` still has quantity 2

#### Scenario: Remove keeps the catalog item
- **WHEN** I remove `Milk` from the list
- **THEN** `Milk` is gone from the list and still in the catalog

#### Scenario: Category set from the list
- **WHEN** `Oat milk` is listed under `Uncategorized` and I open its editor, choose `Dairy` and save
- **THEN** `Oat milk` is listed under `Dairy` and the catalog shows it under `Dairy`

### Requirement: Empty states
With nothing listed outside my cart, the list SHALL say the list is empty and keep the add field usable. With listed items all hidden by the store, search or filters, it SHALL say nothing matches and offer one control that resets them.

#### Scenario: Filters hide everything
- **WHEN** the list holds only Normal items and I turn on the Urgent filter
- **THEN** the screen says nothing matches and offers a reset, and tapping reset shows the items again

### Requirement: Order of matches
The add field SHALL offer at most 8 matching catalog items: first the item whose name is the typed text, then names that start with it, then names that contain it, each group in name order. Empty text SHALL offer no matches.

#### Scenario: Starts-with first
- **WHEN** the catalog holds `Oat milk`, `Milk`, `Milk chocolate` and `Almond milk` and I type `milk`
- **THEN** the matches are `Milk`, `Milk chocolate`, `Almond milk`, `Oat milk`, in that order

### Requirement: Removing from the list empties carts
Removing an item from the list SHALL also take it out of every member's cart, including a cart that holds it after `Buy anyway`. No member SHALL be shown `Already purchased` for an item that was removed and not bought.

#### Scenario: Removed while in Alex's cart
- **WHEN** `Milk` is in Alex's cart and I remove `Milk` from the list
- **THEN** `Milk` is in no cart and Alex sees no `Already purchased` notice for it

#### Scenario: Removed after Buy anyway
- **WHEN** Alex bought `Milk`, it was listed again, I chose `Buy anyway`, and Alex removes `Milk` from the list
- **THEN** `Milk` is not in my cart

### Requirement: An add that shows no new row says why
When an add from the add field leaves no new row in view, the add bar SHALL say why in one line, without an alert or a sheet, and the field SHALL keep focus. When the selected store hides the added item, the line SHALL name the store and offer one control that shows all stores. When the item was already on the list or already in my cart, the line SHALL say so and the list and cart SHALL be unchanged. The line SHALL go when the shopper types again.

#### Scenario: Hidden by the selected store
- **WHEN** `Costco` is selected, `Frozen pizza` is restricted to `Trader Joe's`, and I add `Frozen pizza`
- **THEN** the add bar says it was added and is hidden at `Costco`, and tapping the control beside it shows all stores with `Frozen pizza` on the list

#### Scenario: Already in my cart
- **WHEN** `Milk` is in my cart and I type `Milk` and press Return
- **THEN** the add bar says `Milk` is already in my cart, and `Milk` is still in my cart and not on the list

#### Scenario: Already on the list
- **WHEN** `Bread` is on the list and I type `Bread` and press Return
- **THEN** the add bar says `Bread` is already on the list and the list holds one `Bread` row

### Requirement: Rows at accessibility text sizes
At accessibility text sizes a row SHALL NOT break a name inside a word while the word fits the row's width. The store summary SHALL move below the name instead of sharing its line.

#### Scenario: Largest text size
- **WHEN** the text size is the largest accessibility size and `Bananas` is listed
- **THEN** its row shows `Bananas` unbroken with its store summary below
