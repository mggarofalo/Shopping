## MODIFIED Requirements

### Requirement: Row content
A row SHALL show the item's name, its quantity when one is set, its note for this listing when one is set, the assigned person when one is set, a one-time marking when the item is one-time, and a store summary as defined in `store-views`. A listing note and an item note that are the same text, ignoring case and surrounding spaces, SHALL be shown once. A row SHALL NOT show the words `Only buy here`, `Can buy here` or `Needs store`.

#### Scenario: Full row
- **WHEN** `Milk` is listed with quantity 2, note `whole`, person `Sam`, and no store restriction
- **THEN** its row shows `Milk`, the quantity 2, `whole` and `Sam`, and no store summary

#### Scenario: Bare row
- **WHEN** `Bread`, which has no store restriction, is listed with no quantity, note or person
- **THEN** its row shows `Bread` and nothing else

#### Scenario: One-time row
- **WHEN** `Birthday candles` is listed as a one-time item
- **THEN** its row carries a one-time marking that `Bread`, a catalog item, does not

#### Scenario: The same note twice
- **WHEN** `Milk` has the item note `whole` and is listed with the note `Whole`
- **THEN** its row shows the note once

### Requirement: Rows at accessibility text sizes
At accessibility text sizes a row SHALL NOT break a name inside a word while the word fits the row's width. The store summary SHALL move below the name instead of sharing its line.

#### Scenario: Largest text size
- **WHEN** the text size is the largest accessibility size and `Bananas`, restricted to `Costco`, is listed
- **THEN** its row shows `Bananas` unbroken with `Costco` below
