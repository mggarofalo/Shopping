## MODIFIED Requirements

### Requirement: Result rows
Each row SHALL show the name, `On grocery list` or `In cart` when the item has one active grocery, and its store summary, built exactly as a Catalog row's (store-eligibility), so an archived store reads `<name> (archived)`.

#### Scenario: In cart
- **WHEN** `Milk` is in the shopper's cart
- **THEN** its row shows `In cart` and is labelled `Edit Milk`

#### Scenario: Item with duplicate groceries
- **WHEN** an item has two active groceries and the user chooses it
- **THEN** the alert `Couldn’t add item` shows the system's error text and nothing changes

#### Scenario: Archived-only restriction
- **WHEN** an item is restricted only to Costco, which is archived, and no store is selected
- **THEN** its row reads `Costco (archived)`, as in Catalog
