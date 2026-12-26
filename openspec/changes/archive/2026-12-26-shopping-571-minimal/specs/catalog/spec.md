## MODIFIED Requirements

### Requirement: Browse the catalog
The catalog SHALL list every catalog item grouped by category in Settings order. Each row SHALL show the item's name, its item note, a store summary as defined in `store-views` and whether the item is on the list. A catalog row SHALL NOT show a listing's quantity, note or person, or whose cart the item is in. The catalog SHALL support the same name search as the list. One-time items SHALL NOT appear.

#### Scenario: On-list marking
- **WHEN** `Milk` is on the list and `Bread` is not
- **THEN** the catalog marks `Milk` as on the list and does not mark `Bread`

#### Scenario: Listing details stay on the list
- **WHEN** `Milk` is listed with quantity 2 and the note `whole` and is in Alex's cart
- **THEN** its catalog row is marked as on the list and shows no quantity, no `whole` and no cart
