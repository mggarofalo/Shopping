## MODIFIED Requirements

### Requirement: Category fill candidates
The sheet, titled with the category name, SHALL show `Finding saved items…` and then up to 8 active catalog items in the category, sorted by name, that pass the selected, included and excluded store filters and have no grocery still on the list, judged as `Add to Groceries` judges it: with personal carts, a checked-out grocery is no longer on the list. Grocery search text and `Urgent only` SHALL NOT narrow the candidates.

#### Scenario: Fill dairy
- **WHEN** Dairy is the category filter and `Butter` and `Cheese` are saved in Dairy but not on the list
- **THEN** the sheet lists Butter and Cheese

#### Scenario: Purchased but unarchived grocery
- **WHEN** personal carts are set up and an item's grocery was checked out but is not yet archived
- **THEN** the item is offered again
