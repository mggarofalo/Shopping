## MODIFIED Requirements

### Requirement: One home at a time
The Watch SHALL show one home and SHALL offer no way to change it. It SHALL consider only homes the iPhone's home discovery offers: complete, not deleted, not left or lost. On first use it SHALL take the one with the lowest UUID and save that choice per account. It SHALL keep the saved home while it remains such a home, and otherwise move to the lowest-UUID one. With none, it SHALL show a retained cart or checkout history, the saved home's first, as `Saved Home`.

#### Scenario: Another home arrives
- **WHEN** the Watch has saved a home and a second home with a lower UUID then syncs
- **THEN** the Watch keeps showing the saved home

#### Scenario: Saved home deleted or left
- **WHEN** the saved home is deleted or left and another home is on the Watch
- **THEN** the Watch shows the other home and saves it as its choice

#### Scenario: Saved home read-only
- **WHEN** the shopper's access to the saved home becomes read-only
- **THEN** the Watch keeps showing that home

#### Scenario: Saved home gone, cart or purchases retained
- **WHEN** the saved home's records are no longer usable on the Watch, no other home is, and its private cart or checkout history remains
- **THEN** the Watch shows `Saved Home`, `No stores available`, `Your cart` if the cart has entries, and `Recently cleared`, with Restore disabled

#### Scenario: Saved home gone, nothing retained
- **WHEN** the saved home's records are no longer usable, no other home is, and no cart or checkout history exists
- **THEN** the Watch shows `Set up Shopping` with the waiting message
