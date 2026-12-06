# store-eligibility Specification

## Purpose

Covers purchase rules and how a selected store, include and exclude filters, text and urgency decide which items appear, including Only buy here and Can buy here and the one-line store summary. Purchase rules record where the household is willing to buy an item, not retailer stock.

## Requirements

### Requirement: Purchase rules
Every catalog item and one-time grocery SHALL carry purchase rules: an `Any store` flag and a set of explicit stores. They SHALL record where the household is willing to buy an item, not what a retailer stocks. The item's active stores SHALL be its explicit stores that are active and valid in the home. An item SHALL allow any store when its identity is resolved and either `Any store` is set or it has no explicit stores; an explicit set of only archived stores SHALL NOT count as empty.

#### Scenario: No explicit stores
- **WHEN** an older saved item has `Any store` false and no explicit stores
- **THEN** it is treated as `Any store`

#### Scenario: Archived-only restriction
- **WHEN** an item is restricted to Costco and Costco is archived
- **THEN** the item allows no store, and does not become `Any store`

### Requirement: Availability at a selected store
For an active selected store S, an item SHALL be available when it allows any store or its active stores include S. An archived store SHALL NOT be a shopping destination. An available item SHALL be `Only buy here` when it is not `Any store` and its active stores are exactly S, and `Can buy here` otherwise.

#### Scenario: Only buy here
- **WHEN** Costco is selected and an item is restricted to Costco alone
- **THEN** the item is available and marked `Only buy here`

#### Scenario: Can buy here
- **WHEN** Costco is selected and an item is restricted to Costco and Publix
- **THEN** the item is available and marked `Can buy here`

#### Scenario: Any store
- **WHEN** Costco is selected and an item is `Any store`
- **THEN** the item is available and marked `Can buy here`

#### Scenario: Restricted elsewhere
- **WHEN** Costco is selected and an item is restricted to Publix
- **THEN** the item is not shown

### Requirement: Items with no destination stay visible in All
An item with explicit restrictions but no active stores SHALL be unavailable at every store and still visible when no store is selected, without a warning label. A remembered grocery whose catalog item is missing or unresolved SHALL be visible when no store is selected and SHALL never be available at a store.

#### Scenario: Only store archived
- **WHEN** a grocery may only be bought at Costco, Costco is archived, and no store is selected
- **THEN** the grocery appears on the list, and it appears in no store view

#### Scenario: Unresolved catalog item
- **WHEN** a remembered grocery's catalog item has not arrived yet
- **THEN** it appears when no store is selected and in no store view

### Requirement: Filters only narrow eligibility
A store view SHALL first apply availability at the selected store. Include stores, exclude stores, text, category and urgency filters SHALL combine with AND and SHALL only narrow that set. When the same store is both included and excluded, exclusion SHALL win. `Urgent only` SHALL NOT make an unavailable item available.

#### Scenario: Exclusion wins
- **WHEN** Costco is both included and excluded and an item is restricted to Costco
- **THEN** the item is hidden

#### Scenario: Urgent elsewhere
- **WHEN** Costco is selected, `Urgent only` is on, and an urgent item is restricted to Publix
- **THEN** the item is not shown

### Requirement: Include and exclude use explicit stores
A non-empty include set SHALL match an item only when one of its active explicit stores is included, so an `Any store` item with no explicit stores SHALL NOT match an include filter. An exclude set SHALL match only items with none of the excluded stores among their active stores, so an `Any store` item with no explicit stores SHALL pass an exclude filter.

#### Scenario: Any store and an include filter
- **WHEN** the filter includes Costco and an item is `Any store` with no explicit stores
- **THEN** the item is hidden

#### Scenario: Any store passes an exclude filter
- **WHEN** the filter excludes Costco and an item is `Any store` with no explicit stores
- **THEN** the item is shown, including when Costco is the selected store

### Requirement: Text matching
Text search SHALL match the catalog item name or the one-time grocery title as a substring after folding case, diacritics and character width and collapsing whitespace. Search SHALL NOT match notes.

#### Scenario: Diacritic-insensitive search
- **WHEN** the user searches `jalapeno`
- **THEN** an item named `Jalapeño peppers` matches

#### Scenario: Notes are not searched
- **WHEN** the user searches `organic` and the only match is in an item's notes
- **THEN** no item matches

### Requirement: Store summary text
Rows SHALL summarise purchase rules in one line: `Unresolved purchase rules` for an unresolved identity or a restricted item with no store names to show; `Any Store`, followed by any explicit store names, for an item that allows any store; otherwise the store names in order. An archived store SHALL be labelled `<name> (archived)`. Rows SHALL NOT show `Needs store`. The full summary SHALL remain available to VoiceOver and in the editor.

#### Scenario: Archived store in the summary
- **WHEN** an item is restricted to Costco, which is archived
- **THEN** its row reads `Costco (archived)`

#### Scenario: Any store with saved stores
- **WHEN** an item is `Any store` and also names Costco and Publix
- **THEN** its row reads `Any Store, Costco, Publix`

### Requirement: Store summary truncation
When the full summary does not fit, the row SHALL show the complete leading store names that fit and the number omitted, as `+N`, adding `(includes archived)` when an omitted store is archived.

#### Scenario: Narrow row
- **WHEN** an item names Costco, Publix and Aldi and only one name fits
- **THEN** the row reads `Costco, +2`

### Requirement: Purchase-rule editing
New catalog items and one-time groceries with no stores chosen SHALL be `Any store`. Choosing the first store in the editor SHALL restrict the item; removing the last store SHALL return it to `Any store`. A save SHALL accept explicit stores only when they belong to the home and at least one is active, unless `Any store` is set. Editing purchase rules SHALL change where the same grocery appears; it SHALL NOT change its quantity or cart state or create a store-specific copy.

#### Scenario: Rule edit moves the same grocery
- **WHEN** a grocery restricted to Costco is edited to Publix while Costco is selected
- **THEN** the same grocery leaves the Costco view and appears in the Publix view with its quantity unchanged

#### Scenario: Only archived stores chosen
- **WHEN** a grocery editor save names only archived stores and `Any store` is off
- **THEN** the save fails with `A selected store is unavailable. Choose an active store or Any store and try again.`
