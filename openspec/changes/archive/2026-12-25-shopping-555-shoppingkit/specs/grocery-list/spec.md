## MODIFIED Requirements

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

## ADDED Requirements

### Requirement: Order of matches
The add field SHALL offer at most 8 matching catalog items: first the item whose name is the typed text, then names that start with it, then names that contain it, each group in name order. Empty text SHALL offer no matches.

#### Scenario: Starts-with first
- **WHEN** the catalog holds `Oat milk`, `Milk`, `Milk chocolate` and `Almond milk` and I type `milk`
- **THEN** the matches are `Milk`, `Milk chocolate`, `Almond milk`, `Oat milk`, in that order

### Requirement: Removing from the list empties carts
Removing an item from the list SHALL also take it out of every member's cart. No member SHALL be shown `Already purchased` for an item that was removed and not bought.

#### Scenario: Removed while in Alex's cart
- **WHEN** `Milk` is in Alex's cart and I remove `Milk` from the list
- **THEN** `Milk` is in no cart and Alex sees no `Already purchased` notice for it
