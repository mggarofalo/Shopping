## MODIFIED Requirements

### Requirement: Opening the sheet
The Groceries `Add item` button SHALL open `Add to Groceries` with a `Search catalog` field, already focused, holding the Groceries search text as ordinary, editable search text, and a `Cancel` button (`shopping.grocery.catalogCancel`). The sheet SHALL keep the store, include and exclude stores, category and `Urgent only` that Groceries had when it opened.

#### Scenario: Search carried over
- **WHEN** Groceries is searching `yog` and the user taps `Add item`
- **THEN** the sheet opens with `yog` in its search field

### Requirement: Create a new item from the search
When the search text is not blank, the sheet SHALL offer `Create “<name>”` (`shopping.grocery.catalogAddNew`), where the name has extra spaces removed and its first letter capitalised. It SHALL open the catalog editor with that name, the captured category, and the captured selected and included stores minus excluded ones, or `Any store` when none remain. The editor SHALL offer `Save and Add to List` and not `Save`.

#### Scenario: Create from search
- **WHEN** Costco is selected and the user searches `  sparkling   water` and taps `Create “Sparkling water”`
- **THEN** the editor opens with the name `Sparkling water` restricted to Costco

#### Scenario: System creation
- **WHEN** a Siri handoff asks the app to create `Space pears`
- **THEN** `Add to Groceries` opens with the new-item editor already showing `Space pears`

## REMOVED Requirements

### Requirement: Results
**Reason**: It applied the carried-over Groceries search as a hidden second filter that editing the field could not remove (SHOPPING-376).
**Migration**: Replaced by "Search results".

## ADDED Requirements

### Requirement: Search results
The sheet SHALL list active catalog items allowed by the captured store filters and category, grouped and sorted like the Catalog tab, whose names contain the sheet's search text. Under `Urgent only` it SHALL list only items whose active grocery is `Urgent`. With no result it SHALL show the system's no-search-results view.

#### Scenario: Store scope
- **WHEN** Costco is selected in Groceries
- **THEN** items restricted only to other stores are not listed

#### Scenario: Carried-over search replaced
- **WHEN** the sheet opened with `mil` and the user replaces it with `eggs`
- **THEN** saved items containing `eggs` are listed and `Create “Eggs”` is offered
