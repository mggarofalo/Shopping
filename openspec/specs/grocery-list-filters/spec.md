# grocery-list-filters Specification

## Purpose

Covers how the Groceries tab narrows and shares its list: the store control and picker, the filters sheet and chips, resetting and saving the view, search, and sharing a store's list as text. Which items each filter matches is in `store-eligibility`.

## Requirements

### Requirement: Store control
The `Store` control (`shopping.store.menu`) SHALL show the selected store's name, or `Store` when none is selected, with the accessibility label `<store name>` or `Choose store`. While a store is selected, `Clear selected store` (`shopping.store.clear`) SHALL return to all stores. There SHALL be no `All` row.

#### Scenario: Clear the store
- **WHEN** Costco is selected and the user taps `Clear selected store`
- **THEN** no store is selected and the control reads `Store`

### Requirement: Store picker
The control SHALL open a `Stores` sheet listing active stores in Settings order, with the selected one marked, and `Done`. Choosing a store (`shopping.store.choice.<store id>`) SHALL select it and close the sheet.

#### Scenario: Choose a store
- **WHEN** the user taps `Costco` in the sheet
- **THEN** the sheet closes and Costco is selected

### Requirement: Store picker counts
On Groceries, each store SHALL show its `Only buy here` and `Can buy here` counts, which store-eligibility's Store counts defines, marked with the rows' closed and open padlocks (`lock.fill`, `lock.open.fill`); the legacy `In cart` picker shows none (legacy-cart). Its accessibility value SHALL be `<N> only buy here, <M> can buy here`, prefixed `Selected. ` for the selected store.

#### Scenario: Counts ignore search
- **WHEN** the user searches `milk` and opens the store picker
- **THEN** each store's counts still reflect the whole outstanding list

#### Scenario: Selected store
- **WHEN** Costco is selected with two Costco-only groceries and three that can be bought there
- **THEN** VoiceOver reads Costco's value as `Selected. 2 only buy here, 3 can buy here`

### Requirement: Filters sheet
The `Filters` button (`shopping.filters`) SHALL open a `Filters` sheet with `Urgent only`; one `Category` choice from `Any category` and the active categories, where tapping the chosen category again clears it; `Include stores` and `Exclude stores` over the active stores (`shopping.filters.include.<store id>`, `shopping.filters.exclude.<store id>`); `Reset filters`; and `Done`.

#### Scenario: One category
- **WHEN** Dairy is chosen and the user taps `Bakery`
- **THEN** only Bakery is chosen

### Requirement: Filter count and chips
The button SHALL read `Filters N` when N filters are active, counting each included store, each excluded store, `Urgent only` and a category, but not the selected store. Each active filter SHALL appear as a chip (`Urgent`, the category name, `Includes <store>`, `Excludes <store>`), labelled `Remove <chip> filter`, that removes only that filter.

#### Scenario: Filter count
- **WHEN** the user includes Costco, excludes Publix and turns on `Urgent only`
- **THEN** the button reads `Filters 3`

#### Scenario: Remove one chip
- **WHEN** the user taps the `Urgent` chip
- **THEN** `Urgent only` turns off and the other filters stay

### Requirement: Reset filters clears the whole view
`Reset filters`, in the sheet or in the empty state, and `Show all` in a save toast SHALL clear the search text, the selected store, include and exclude stores, the category and `Urgent only`.

#### Scenario: Reset with a store selected
- **WHEN** Costco is selected, the search is `milk` and the user taps `Reset filters`
- **THEN** no store is selected, the search is empty and no filter is active

### Requirement: Filters persist per home
The selected store, include and exclude stores, `Urgent only` and category SHALL be saved on the device per home and restored when that home is selected again, including after relaunch. An iCloud home's saved view SHALL be keyed to the account and home, and the device-local home's to its household ID. Once the home's list is resolved, stores and categories that are no longer active SHALL be dropped from the saved view; while it is unresolved the saved view SHALL be kept unchanged.

#### Scenario: Switching homes
- **WHEN** the user selects Costco in Home A, switches to Home B and back to Home A
- **THEN** Costco is selected again in Home A and Home B keeps its own view

#### Scenario: Archived store dropped
- **WHEN** the saved view selects Costco and Costco is archived
- **THEN** no store is selected

#### Scenario: List briefly unresolved
- **WHEN** the saved view selects Costco and the home's list is briefly unresolved, then resolves with Costco still active
- **THEN** Costco is still selected, including after relaunch

### Requirement: Search
Groceries SHALL offer a search field with the prompt `Search groceries`, always visible below the title, that narrows rows by name. Search text SHALL NOT be saved across launches. It SHALL be shared between Groceries, `In cart` and My cart and cleared when the home changes.

#### Scenario: Search narrows
- **WHEN** the user types `ban`
- **THEN** only rows whose names contain `ban`, such as `Bananas`, remain

#### Scenario: Search follows into the cart
- **WHEN** the user searches `milk` on Groceries and opens the cart
- **THEN** the cart screen shows the same search text and is narrowed by it

### Requirement: Share a store's list as text
With a store selected, `Share store list` SHALL open the system share sheet with the names of store-eligibility's shareable set for that store. The text SHALL hold one name per line in list order, with no headings, quantities, notes or de-duplication. Each name SHALL be split at line breaks, each piece trimmed and empty pieces dropped, then joined with spaces; a name that ends up empty SHALL be left out.

#### Scenario: Filters ignored
- **WHEN** Costco is selected, the search is `milk`, and Costco has `Milk` and `Eggs` outstanding
- **THEN** the shared text is two lines, `Milk` and `Eggs`, in list order

### Requirement: Share control state
The share control SHALL be disabled when there is nothing to share. Its accessibility label SHALL be `Share store list for <store>` and its hint `Shares all outstanding items for this store, ignoring search and other filters`. A tap while the list is being re-read SHALL open the sheet when that read finishes, unless the selected store changed.

#### Scenario: Everything carted
- **WHEN** every grocery available at the selected store is in my cart
- **THEN** `Share store list` is disabled

### Requirement: Add stays reachable while searching
While the Groceries search is active, the navigation bar SHALL keep its title and buttons, including `Add item` (`shopping.addGrocery`), so the user can open Add to Groceries with the search text.

#### Scenario: Add while searching
- **WHEN** the user types `gran` in `Search groceries`
- **THEN** `Add item` is still shown and tapping it opens Add to Groceries with `gran` in its search field
