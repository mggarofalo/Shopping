## MODIFIED Requirements

### Requirement: Buy anyway
A cart entry that someone else already purchased SHALL show `Already purchased by another shopper.` and SHALL be left out of ordinary checkout. When the home accepts changes and the entry is available at the selected store, its card SHALL offer `Buy anyway` (identifier `watch.item.buyAnyway`), which SHALL check out that one entry and acknowledge only the purchases known when the row was read. No preview or result screen SHALL be shown; the row leaves the cart and joins `Recently cleared`.

#### Scenario: Buy anyway
- **WHEN** the shopper taps `Buy anyway`
- **THEN** that entry alone is purchased, and the card closes back to the list

#### Scenario: Second purchase arrives
- **WHEN** another purchase of the item syncs after the row was read and the shopper taps `Buy anyway`
- **THEN** nothing is purchased and the Watch says `This item was already purchased. Choose Buy anyway to continue.`
