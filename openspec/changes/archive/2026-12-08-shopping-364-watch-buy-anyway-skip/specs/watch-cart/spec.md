## MODIFIED Requirements

### Requirement: Buy anyway
A cart entry that someone else already purchased SHALL show `Already purchased by another shopper.` and SHALL be left out of ordinary checkout. When the home accepts changes and the entry is available at the selected store, its card SHALL offer `Buy anyway` (identifier `watch.item.buyAnyway`), which SHALL check out that one entry and acknowledge only the purchases known when the row was read. No preview or result screen SHALL be shown; the row leaves the cart and joins `Recently cleared`.

#### Scenario: Buy anyway
- **WHEN** the shopper taps `Buy anyway`
- **THEN** that entry alone is purchased, and the open card reads `This item has changed. Return to the list to see the latest groceries.`

#### Scenario: Second purchase arrives
- **WHEN** another purchase of the item syncs after the row was read and the shopper taps `Buy anyway`
- **THEN** nothing is purchased, the Watch says `This item was already purchased. Choose Buy anyway to continue.` and rereads, so a second tap acknowledges the new purchase

## ADDED Requirements

### Requirement: Buy anyway that purchases nothing
When Buy anyway purchases nothing, the Watch SHALL say the item was already purchased only when the entry has a purchase the row did not acknowledge, and otherwise SHALL say the entry changed. Either way it SHALL reread its store, so the next tap uses a fresh row.

#### Scenario: Entry changed before Buy anyway
- **WHEN** the entry, its purchase rules or the need changed after the row was read and the shopper taps `Buy anyway`
- **THEN** nothing is purchased, the Watch says `This cart entry changed. Review it and try again.` and rereads
