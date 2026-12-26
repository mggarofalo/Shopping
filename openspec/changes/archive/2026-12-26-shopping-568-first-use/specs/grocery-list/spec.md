## ADDED Requirements

### Requirement: Category and name order
The list SHALL be grouped by category, with categories in the order set in Settings and items with no category under `Uncategorized`, which SHALL come last. Within a category, items SHALL be in name order. Purchase rules and stores SHALL NOT be used as grouping keys.

#### Scenario: Category order
- **WHEN** Settings orders categories `Produce`, `Dairy` and the list holds `Butter` (Dairy) and `Apples` (Produce)
- **THEN** the `Produce` section with `Apples` is shown above the `Dairy` section with `Butter`

#### Scenario: Uncategorized last
- **WHEN** the list holds `Tape` with no category and `Apples` (Produce)
- **THEN** the `Uncategorized` section with `Tape` is shown below the `Produce` section

#### Scenario: Name order
- **WHEN** the Dairy section holds `Milk` and `Butter`
- **THEN** `Butter` is listed before `Milk`

### Requirement: Listing details start blank
Quantity, the listing note and the assigned person SHALL belong to the current listing only. Listing an item again SHALL start with no quantity, no listing note and no person, whatever the previous listing held.

#### Scenario: Quantity is not remembered
- **WHEN** `Milk` is listed with quantity 3 and person `Sam`, is checked out, and is added again
- **THEN** the new `Milk` row has no quantity and no person

## MODIFIED Requirements

### Requirement: Row content
A row SHALL show the item's name, its quantity when one is set, its note for this listing when one is set, the assigned person when one is set, a one-time marking when the item is one-time, and a store summary as defined in `store-views`. A row SHALL NOT show the words `Only buy here`, `Can buy here` or `Needs store`.

#### Scenario: Full row
- **WHEN** `Milk` is listed with quantity 2, note `whole`, person `Sam`, and no store restriction
- **THEN** its row shows `Milk`, the quantity 2, `whole`, `Sam` and `Any store`

#### Scenario: Bare row
- **WHEN** `Bread` is listed with no quantity, note or person
- **THEN** its row shows `Bread` and its store summary and nothing else

#### Scenario: One-time row
- **WHEN** `Birthday candles` is listed as a one-time item
- **THEN** its row carries a one-time marking that `Bread`, a catalog item, does not

### Requirement: Edit a listed item
The shopper SHALL be able to change a listed item's quantity, listing note and person, and its item's category and stores, in one editor opened from the list, and to remove it from the list. Quantity SHALL be blank or a whole number from 1 to 99; other input SHALL be refused without clearing the existing quantity. A category or stores set there SHALL be the item's from then on, as if set in the catalog. Removing an item from the list SHALL keep its catalog item.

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
- **WHEN** the list holds only `Apples` (Produce) and I set the category filter to `Dairy`
- **THEN** the screen says nothing matches and offers a reset, and tapping reset shows the items again

## REMOVED Requirements

### Requirement: Grouping by category
**Reason**: Urgency is removed, and a requirement that loses a scenario is restated under a new name.
**Migration**: See `Category and name order`.

### Requirement: Listing details are fresh each time
**Reason**: Urgency is removed, and a requirement that loses a scenario is restated under a new name.
**Migration**: See `Listing details start blank`.
