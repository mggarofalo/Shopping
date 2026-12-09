## MODIFIED Requirements

### Requirement: Buy anyway
A cart entry with an Already purchased notice SHALL show `Already purchased.` and SHALL be left out of ordinary checkout. When the home accepts changes and the entry is available at the selected store, its card SHALL offer `Buy anyway` (identifier `watch.item.buyAnyway`), which SHALL check out that one entry and acknowledge only the purchases known when the row was read. No preview or result screen SHALL be shown; the row leaves the cart and joins `Recently cleared`.

#### Scenario: Buy anyway
- **WHEN** the shopper taps `Buy anyway`
- **THEN** that entry alone is purchased, and the card closes back to the list

#### Scenario: Second purchase arrives
- **WHEN** another purchase of the item syncs after the row was read and the shopper taps `Buy anyway`
- **THEN** nothing is purchased, the Watch says `This item was already purchased. Choose Buy anyway to continue.` and rereads, so a second tap acknowledges the new purchase

#### Scenario: Own purchase on another device
- **WHEN** the shopper bought `Milk` on their iPhone while an older `Milk` entry is in their cart on the Watch
- **THEN** the Watch row shows `Already purchased.`, not a purchase by another shopper
