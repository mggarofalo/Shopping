# store-eligibility Specification

## Purpose

Covers purchase rules and how a selected store, include and exclude filters, text, category and urgency decide which groceries and catalog items appear, including `Only buy here` and `Can buy here`, store counts, the store list that can be shared, the one-line store summary and the purchase-rules editor. Purchase rules record where the household is willing to buy an item, not retailer stock. How the store picker and filters sheet look is in grocery-list-filters; row symbols are in grocery-list. Each editor's starting purchase rules are in grocery-item-editor, catalog-editor and add-to-groceries. This spec owns the store-count and shareable-set rules that grocery-list-filters and watch-app present.

## Requirements

### Requirement: Purchase rules
Every catalog item and one-time grocery SHALL carry purchase rules: an `Any store` flag and a set of explicit stores. They SHALL record where the household is willing to buy an item, not what a retailer stocks. An item's active stores SHALL be its explicit stores that are active in the home. A resolved item SHALL allow any store when `Any store` is set or it has no explicit stores. Every catalog item save SHALL store `Any store` on when the item has no explicit stores.

#### Scenario: No explicit stores
- **WHEN** an older saved item has `Any store` off and no explicit stores
- **THEN** it is treated as `Any store`

#### Scenario: Save with no stores
- **WHEN** the Catalog editor saves an item with `Any store` off and no stores, or a one-time grocery with no stores is remembered as a new item
- **THEN** the saved item has `Any store` on

### Requirement: Archived-only restrictions stay restricted
An explicit store set whose stores are all archived SHALL NOT count as empty: the item SHALL allow no store and SHALL NOT become `Any store`. Restoring the store SHALL restore the same restriction without recreating it.

#### Scenario: Archived-only restriction
- **WHEN** an item is restricted to Costco and Costco is archived
- **THEN** the item allows no store, and does not become `Any store`

#### Scenario: Store restored
- **WHEN** Costco is restored
- **THEN** the item is available at Costco again with `Only buy here`

### Requirement: Availability at a selected store
For an active selected store S, an item SHALL be available when it allows any store or its active stores include S. An archived store SHALL NOT be a shopping destination. An available item SHALL be `Only buy here` when it is not `Any store` and its active stores are exactly S, and `Can buy here` otherwise.

#### Scenario: Only buy here
- **WHEN** Costco is selected and an item is restricted to Costco and the archived Publix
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
An item with explicit restrictions but no active stores SHALL be unavailable at every store and still visible when no store is selected, without a warning label. A grocery with unresolved identity (a remembered grocery whose catalog item is missing, or an unknown kind) SHALL be visible when no store is selected and SHALL never be available at a store or match an include filter.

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

#### Scenario: Any store with a saved store
- **WHEN** the filter excludes Costco and an item is `Any store` and also names Costco
- **THEN** the item is hidden

### Requirement: Text matching
Text search SHALL match the catalog item name or the one-time grocery title as a substring after folding case, diacritics and character width and collapsing runs of whitespace. Empty search text SHALL match everything. Search SHALL NOT match notes.

#### Scenario: Diacritic-insensitive search
- **WHEN** the user searches `jalapeno`
- **THEN** an item named `Jalapeño peppers` matches

#### Scenario: Notes are not searched
- **WHEN** the user searches `organic` and the only match is in an item's notes
- **THEN** no item matches

### Requirement: Category filter
On Groceries, a category filter SHALL match a remembered grocery by its catalog item's category and a one-time grocery by its own category; uncategorized groceries SHALL NOT match. In Catalog, a set of selected categories SHALL match an item in any one of them. Archived catalog items SHALL be left out of Catalog filtering unless archived items are requested.

#### Scenario: One-time category
- **WHEN** the category filter is Bakery and a one-time `Birthday cake` is in Bakery
- **THEN** `Birthday cake` is shown

### Requirement: Store counts
For each active store, the app SHALL count outstanding groceries that are `Only buy here` and `Can buy here` there, over every active need before text, category, urgency, include and exclude filters. It SHALL leave out needs in my cart, needs carrying a live legacy cart flag, needs with unresolved identity or a store from another home, and IDs whose copies disagree. Stores with nothing SHALL count zero.

#### Scenario: Counts by rule
- **WHEN** `Paper towels` may only be bought at Costco and `Milk` is `Any store`
- **THEN** Costco counts 1 `Only buy here` and 1 `Can buy here`, and Publix counts 0 and 1

#### Scenario: Carted needs leave the counts
- **WHEN** I move `Milk` to my cart
- **THEN** every store's `Can buy here` count drops by 1

### Requirement: Shareable store list
With an active store selected, the groceries offered by `Share store list` SHALL be those counted for that store under Store counts, `Only buy here` and `Can buy here` together. With no store selected, or an archived one, nothing SHALL be shareable.

#### Scenario: Shareable set
- **WHEN** Costco is selected, search is `milk`, and `Milk` (`Any store`) and `Paper towels` (Costco only) are outstanding
- **THEN** both are shareable

### Requirement: Store summary text
Rows SHALL summarise purchase rules in one line: `Unresolved purchase rules` for an unresolved identity or a restricted item with no store names to show; `Any store`, followed by any explicit store names, for an item that allows any store; otherwise the store names. Names SHALL sort as Finder does, ignoring case and with numbers in numeric order, ties broken by code point; an archived store SHALL read `<name> (archived)`. Rows SHALL NOT show `Needs store`.

#### Scenario: Archived store in the summary
- **WHEN** an item is restricted to Costco, which is archived
- **THEN** its row reads `Costco (archived)`

#### Scenario: Any store with saved stores
- **WHEN** an item is `Any store` and also names Publix and Costco
- **THEN** its row reads `Any store, Costco, Publix`

#### Scenario: Lowercase store name
- **WHEN** an item is restricted to Costco and aldi
- **THEN** its row reads `aldi, Costco`

### Requirement: Where the summary is read
On grocery rows the full summary SHALL stay in the row's VoiceOver value; Catalog rows read it in their label (catalog). `Add to Groceries` rows use the Catalog row summary (add-to-groceries); Siri has its own form (siri-actions).

#### Scenario: Where the summary is read
- **WHEN** VoiceOver focuses a grocery row
- **THEN** the full store summary is in the row's value

### Requirement: Store summary truncation
When the full summary does not fit, the row SHALL show the leading store names that fit in full, then the number omitted as `+N`, adding `(includes archived)` when an omitted store is archived. `Any store` SHALL always stay first when it applies.

#### Scenario: Narrow row
- **WHEN** an item names Aldi, Costco and Publix and only one name fits
- **THEN** the row reads `Aldi, +2`

#### Scenario: Archived name omitted
- **WHEN** an item names Aldi and the archived Costco and only one name fits
- **THEN** the row reads `Aldi, +1 (includes archived)`

### Requirement: Purchase-rules editor
Editors SHALL offer a `Where to buy` section with `Add store` (identifier `shopping.tags.addStore`), an `Any store` pill (identifier `shopping.purchase.anyStore`) and one pill per active store (identifier `shopping.purchase.store.<store UUID>`), read by VoiceOver as `Selected` or `Not selected`. An archived store SHALL appear only while chosen, as `<name> · Archived`. `Any store` SHALL read as selected when it is on or no store is chosen.

#### Scenario: Archived store in the editor
- **WHEN** the user edits an item restricted to the archived Costco
- **THEN** the editor shows a selected `Costco · Archived` pill and no other archived stores

### Requirement: Choosing stores in the editor
Choosing the first store SHALL turn `Any store` off and restrict the item; removing the last store SHALL return it to `Any store`. With stores chosen, tapping `Any store` SHALL toggle it while keeping the stores. A store added through `Add store` SHALL be chosen.

#### Scenario: Any store kept with stores
- **WHEN** Costco is chosen and the user turns on `Any store`
- **THEN** the editor says `Can buy at any store; the saved stores remain available if you turn this off.`

#### Scenario: Last store removed
- **WHEN** Costco is the only chosen store and the user deselects it
- **THEN** the `Any store` pill reads `Selected`

### Requirement: Editor hints for unusable stores
When a chosen store is not valid in this home, the editor SHALL say `Remove unavailable stores, then choose where to buy.` and offer `Remove unavailable stores`. When `Any store` is off and every chosen store is archived, it SHALL say `Choose an active store or turn on Any store.` Neither hint SHALL disable Save.

#### Scenario: Only archived stores chosen
- **WHEN** an item is restricted only to the archived Costco
- **THEN** the editor says `Choose an active store or turn on Any store.`

### Requirement: Saving purchase rules
A save SHALL accept explicit stores only when every one belongs to the home (else `scopeChanged`) and, unless `Any store` is set, at least one is active or the rule equals the saved one unchanged (else `storeNotFound`). Any save naming a store that no longer exists SHALL fail with `storeNotFound`.

#### Scenario: Only archived stores chosen
- **WHEN** a grocery editor save changes the rule to only archived stores with `Any store` off
- **THEN** nothing is saved and the editor says `A selected store is unavailable. Choose an active store or Any store and try again.`

#### Scenario: Deleted store
- **WHEN** a remembered or one-time save names a store that was deleted meanwhile
- **THEN** nothing is saved and the editor says `A selected store is unavailable. Choose an active store or Any store and try again.`

#### Scenario: Unchanged archived-only rule
- **WHEN** Costco is archived and the user changes only the quantity of a grocery that may only be bought at Costco
- **THEN** the save succeeds and the item stays restricted to Costco

### Requirement: Any store flag on save
Creating a catalog item, or saving a remembered grocery, with no stores SHALL store `Any store` on. Saving an existing item from the Catalog editor, or remembering a one-time grocery as a new item, SHALL store the flag as given; an item with no explicit stores SHALL still be treated as `Any store`.

#### Scenario: Any store flag on save
- **WHEN** the user removes the last store from an existing item in the Catalog editor and saves
- **THEN** the item stores `Any store` off with no stores and is still treated as `Any store`

### Requirement: Rule edits move the same grocery
Editing purchase rules SHALL change where the same grocery appears. It SHALL NOT change its quantity or cart state or create a store-specific copy.

#### Scenario: Rule edit moves the same grocery
- **WHEN** a grocery restricted to Costco is edited to Publix while Costco is selected
- **THEN** the same grocery leaves the Costco view and appears in the Publix view with its quantity unchanged
