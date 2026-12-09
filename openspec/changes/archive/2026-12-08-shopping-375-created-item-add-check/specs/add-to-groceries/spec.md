## MODIFIED Requirements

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
