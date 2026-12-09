## MODIFIED Requirements

### Requirement: Empty states
When a completed read shows no rows, Groceries SHALL distinguish an empty list from a filtered one. With no outstanding grocery outside my cart it SHALL show `Your grocery list`, `Add an item to get started.` and `Add item`. Otherwise it SHALL show `No matching groceries`, the filtered hint and `Reset filters`. The state SHALL carry the identifier `shopping.emptyState`.

#### Scenario: Empty list
- **WHEN** nothing is outstanding
- **THEN** the screen shows `Your grocery list` and `Add item`, even if a store is selected

#### Scenario: Filters hide everything
- **WHEN** the list has items but `Urgent only` matches none
- **THEN** the screen shows `No matching groceries` and `Reset filters`

## ADDED Requirements

### Requirement: Filtered empty-state hint
With a store selected the filtered hint SHALL read `Clear the selected store, or try another store, search, or filters. Your shared grocery list is unchanged.`; with none selected it SHALL read `Try another search or filters. Your shared grocery list is unchanged.` It SHALL NOT name an `All` control.

#### Scenario: Store selected
- **WHEN** Costco is selected and no outstanding grocery can be bought there
- **THEN** the hint begins `Clear the selected store`

#### Scenario: No store selected
- **WHEN** no store is selected and the search matches nothing
- **THEN** the hint reads `Try another search or filters. Your shared grocery list is unchanged.`
