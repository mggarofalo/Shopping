# saved-carts Specification

## Purpose

Covers personal carts kept for homes other than the one on screen, including homes that were deleted, left or never mounted on this device: how they are found, listed, named and opened. The cart behaviour inside a saved cart is in `personal-cart`.

## Requirements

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

### Requirement: Saved cart detail
Opening a saved cart row SHALL show `Opening saved cart…` and then that home's cart on the My cart screen, with its own search (prompt `Search groceries`) and no store selection or filters, so `Check out` captures for `All stores`, a `Saved cart home` header (identifier `shopping.personalCart.savedHome`) whose value is the home label, and a `My purchases` toolbar link to that home's purchase history. Review and other-home links SHALL appear only when that home is the selected one.

#### Scenario: Remove after home disappears
- **WHEN** the user opens a saved cart whose home was deleted, taps `Granola` and taps `Remove from my cart`
- **THEN** the saved cart shows `Your cart is empty in this view`

### Requirement: Saved cart home names
A saved cart SHALL be named by its home's current name when exactly one valid home root and list match it, even while a deletion of that home is recorded but unfinished. Otherwise deletion records SHALL be checked: the recorded home name when exactly one record matches, and `Saved Home` when more than one matches or the recorded name is blank.

#### Scenario: Deleted home
- **WHEN** the owner deleted `Beach House`, where I still have saved cart entries
- **THEN** its saved cart is labelled `Beach House`

#### Scenario: Deletion recorded but unfinished
- **WHEN** a deletion of `Beach House` is recorded but the home still exists and was renamed `Lake House`
- **THEN** its saved cart is labelled `Lake House`

#### Scenario: Unresolvable home
- **WHEN** a saved cart's home and deletion record are both unavailable on this device
- **THEN** its saved cart is labelled `Saved Home`

#### Scenario: Two homes with one name
- **WHEN** I own a home named `Home` and am a member of another home named `Home`
- **THEN** their saved carts are labelled `Home · Owner` and `Home · Member`

### Requirement: Saved cart names without a deletion record
With no valid live home and no matching deletion record, a saved cart SHALL be named `Saved Home`. Same-name labels follow home-lifecycle; an unresolved `Saved Home` gets a generated tag. Names SHALL be resolved against all known homes, so the same cart always gets the same label.

#### Scenario: Saved cart names without a deletion record
- **WHEN** no deletion record matches and exactly one valid home root and list match
- **THEN** the saved cart is labelled with the home's current name
