## MODIFIED Requirements

### Requirement: Suggestions footer
The footer SHALL read `Showing saved items available for <store>. Clear the store on Groceries to reuse other Catalog items.` when a store was selected, and `Choosing a suggestion is explicit. Typing does not change your Catalog or grocery list.` otherwise.

#### Scenario: No store
- **WHEN** no store was selected
- **THEN** the footer says choosing a suggestion is explicit

#### Scenario: Store selected
- **WHEN** the editor opened with Costco selected
- **THEN** the footer reads `Showing saved items available for Costco. Clear the store on Groceries to reuse other Catalog items.`

### Requirement: Catalog name collision
When a save would give a catalog item the same name as another item, the editor SHALL show the collision message ("Collision message names what is shown") and offer `Create distinct item` (`shopping.grocery.createDistinct`). While remembering a one-time item it SHALL also offer `Use existing <name>` for each active match. Changing the name SHALL clear the message.

#### Scenario: Create distinct
- **WHEN** the user taps `Create distinct item`
- **THEN** a second catalog item with that name is created

#### Scenario: Use the match
- **WHEN** a promotion collides with `Milk` and the user taps `Use existing Milk`
- **THEN** the editor switches to `Use existing` with `Milk` chosen

## ADDED Requirements

### Requirement: Collision message names what is shown
The message SHALL read `A remembered item already has this name. ` followed by `Choose an existing match above or explicitly create a distinct item.` when a colliding item is among the Suggestions, `Use an existing item below or explicitly create a distinct item.` when `Use existing <name>` is offered, and `Change the name or explicitly create a distinct item.` otherwise.

#### Scenario: Rename an existing grocery
- **WHEN** the user renames grocery `Oat milk` to `Milk`, which another catalog item already has
- **THEN** the editor says `A remembered item already has this name. Change the name or explicitly create a distinct item.`

#### Scenario: Promotion collides
- **WHEN** remembering a one-time `milk` collides with active `Milk`
- **THEN** the editor says `A remembered item already has this name. Use an existing item below or explicitly create a distinct item.` above `Use existing Milk`

#### Scenario: Archived match
- **WHEN** a new item's name matches only an archived catalog item
- **THEN** the editor says `A remembered item already has this name. Change the name or explicitly create a distinct item.`
