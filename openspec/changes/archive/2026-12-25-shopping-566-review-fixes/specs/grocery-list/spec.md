## ADDED Requirements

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

## MODIFIED Requirements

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

### Requirement: Category and store while adding
While adding, once something is typed, the app SHALL offer an optional way to set the new item's category and stores without leaving the list. Skipping it SHALL leave the item under `Uncategorized` with `Any store`.

#### Scenario: Category chosen while adding
- **WHEN** I type `Kale`, choose category `Produce` and press Return
- **THEN** `Kale` is listed under `Produce` and its catalog item has category `Produce`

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
