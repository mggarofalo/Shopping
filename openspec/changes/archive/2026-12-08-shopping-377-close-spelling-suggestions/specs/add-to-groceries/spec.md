## MODIFIED Requirements

### Requirement: Search results
The sheet SHALL list active catalog items allowed by the captured store filters and category, grouped and sorted like the Catalog tab, whose names contain the sheet's search text, plus up to 5 whose names are close spellings of it (the grocery editor's fuzzy rule). `Create` SHALL stay offered. Under `Urgent only` it SHALL list only items whose active grocery is `Urgent`. With no result it SHALL show the system's no-search-results view.

#### Scenario: Store scope
- **WHEN** Costco is selected in Groceries
- **THEN** items restricted only to other stores are not listed

#### Scenario: Carried-over search replaced
- **WHEN** the sheet opened with `mil` and the user replaces it with `eggs`
- **THEN** saved items containing `eggs` are listed and `Create “Eggs”` is offered

#### Scenario: Misspelled search
- **WHEN** `Banana` is saved and the user searches `bananna`
- **THEN** `Add Banana` is listed and `Create “Bananna”` is still offered
