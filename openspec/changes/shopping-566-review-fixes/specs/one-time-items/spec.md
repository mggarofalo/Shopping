## MODIFIED Requirements

### Requirement: Add a one-time item
While adding, the shopper SHALL be able to mark a new item as one-time. A one-time item SHALL be listed like any other item, with the same listing details, category and purchase rules available, both while adding and afterwards in the listed item's editor.

#### Scenario: Listed like any other
- **WHEN** I add `Birthday candles` as one-time with category `Party`
- **THEN** `Birthday candles` is on every member's list under `Party`

#### Scenario: Category set afterwards
- **WHEN** `Birthday candles` was added as one-time with no category, and I open its editor on the list, choose `Party` and save
- **THEN** `Birthday candles` is listed under `Party` and is still not in the catalog
