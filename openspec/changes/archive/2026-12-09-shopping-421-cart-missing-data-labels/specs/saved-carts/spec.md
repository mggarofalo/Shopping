## MODIFIED Requirements

### Requirement: Every cart scope stays reachable
Every home and list where my saved cart has entries or purchase history SHALL remain reachable as a saved cart, even when that home is no longer available, without recreating the home.

#### Scenario: Home deleted
- **WHEN** a home with items in my cart is deleted by its owner
- **THEN** the cart is still listed under Saved carts and its entries can be removed

### Requirement: Saved carts entry points
In the selected home, My cart SHALL link `Carts from other homes` (identifier `shopping.personalCart.otherHomes`) when another home's saved cart has entries or purchase history, and the link SHALL open `Saved carts` limited to those homes. Every entry screen SHALL link `Saved personal carts` (identifier `shopping.home.savedCarts`) to `Saved carts`.

#### Scenario: Other home has only history
- **WHEN** my only activity in another home is a past checkout
- **THEN** My cart in the selected home shows `Carts from other homes`

#### Scenario: Entry screen
- **WHEN** the app shows an entry screen and a personal cart service exists
- **THEN** it offers `Saved personal carts`

### Requirement: Saved carts list
The `Saved carts` list SHALL show one row per home whose saved cart has entries or purchase history, with a cart icon, the home's label and a summary: its first three entry titles in Finder order, joined by `, `, or `Purchase history` when it has no entries. Rows SHALL be ordered by home label in Finder order, then home UUID and list UUID. Each row's accessibility label SHALL be `Saved personal cart, <home label>, <summary>`. A read failure SHALL show its error text.

#### Scenario: Summary
- **WHEN** a saved cart holds `Tea`, `Milk`, `Eggs` and `Bread`
- **THEN** its row summary reads `Bread, Eggs, Milk`, on every launch

#### Scenario: Row order
- **WHEN** I have saved carts in `Household` and `Apartment`
- **THEN** the `Apartment` row is listed above the `Household` row

#### Scenario: History only
- **WHEN** a saved cart has no entries but has a past checkout
- **THEN** its row summary reads `Purchase history`

#### Scenario: Only added and removed
- **WHEN** my only activity in a home was adding `Milk` to my cart and removing it
- **THEN** `Saved carts` lists no row for that home
