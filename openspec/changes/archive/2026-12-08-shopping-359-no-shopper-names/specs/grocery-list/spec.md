## MODIFIED Requirements

### Requirement: Row content
Each row SHALL show the name, which is the catalog item's current name for a remembered need and the need's title otherwise. It SHALL show the assigned person in parentheses after the name, the urgent symbol, the purchase-rule summary, `One-time` for one-time needs, the need's purchase notes (not the item's notes) and `N×` only when a quantity is set. Other shoppers' carts SHALL appear as cart-presence describes, without names.

#### Scenario: Assigned person
- **WHEN** `Milk` is assigned to Alex
- **THEN** the row reads `Milk (Alex)`, or `Milk (Alex (archived))` after Alex is archived, or `Milk (Person unavailable)` when the person is not valid in this home

#### Scenario: Catalog rename
- **WHEN** the catalog item behind a grocery is renamed from `Yoghurt` to `Yogurt`
- **THEN** the grocery row reads `Yogurt`
