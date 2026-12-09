## MODIFIED Requirements

### Requirement: Store counts
Each store in `Stores` SHALL show two counts, `Only buy here` (closed padlock) and `Can buy here` (open padlock), as defined by store-eligibility's Store counts, whatever store is selected, counting only needs the groceries list may show. Another shopper's cart SHALL NOT reduce the counts. Each button SHALL have identifier `watch.store.<store UUID>` and read `N only buy here, M can buy here`, prefixed `Selected. ` for the selected store.

#### Scenario: Counts stable across stores
- **WHEN** the shopper switches from Costco to Publix with no cart change
- **THEN** each store's counts are unchanged

#### Scenario: Own cart reduces the count
- **WHEN** the shopper adds an Any store grocery to the cart
- **THEN** every store's `Can buy here` count drops by one

#### Scenario: Read-only home
- **WHEN** the shopper's access to the home becomes read-only
- **THEN** every store shows `0 only buy here, 0 can buy here`

### Requirement: Which groceries are listed
The groceries list SHALL show outstanding needs that are available at the selected store and not in the shopper's own cart, only while the home accepts this shopper's changes. A need whose records have not fully arrived SHALL be left out until they do.

#### Scenario: Restricted to another store
- **WHEN** Publix is selected and `Paper towels` may only be bought at Costco
- **THEN** `Paper towels` is not listed

#### Scenario: Read-only home
- **WHEN** the shopper's access to the home becomes read-only
- **THEN** the groceries list reads `Household changes are unavailable. Your personal cart and purchases are saved.`

#### Scenario: Nothing left
- **WHEN** nothing is left to get at the selected store
- **THEN** the list reads `Nothing to get here`
