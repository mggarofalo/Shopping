## MODIFIED Requirements

### Requirement: Rule changes and re-adds record demand
With personal carts set up, a real change to a catalog item's `Any store` flag or stores, or to a store's archived state, SHALL write demand records for the affected active needs in the same save; reassigning an equal value SHALL NOT. A new need for a catalog item SHALL record which earlier archived, cleared or fulfilled needs for the same item and list it replaces.

#### Scenario: Store archived
- **WHEN** Costco is archived and `Paper towels` may only be bought at Costco
- **THEN** the same save writes a demand record for the active `Paper towels` need

#### Scenario: Restored after being replaced
- **WHEN** with personal carts set up the user removes `Milk` (A), adds `Milk` (B), removes B, then restores A from Recently cleared
- **THEN** A is not restored and the toast reads `Nothing restored. These groceries were already restored or have newer changes.`

#### Scenario: Replacement after checkout
- **WHEN** `Milk` was checked out and the user adds `Milk` again
- **THEN** the new need's demand record names the checked-out `Milk` need as replaced

### Requirement: Replaced needs count as fulfilled
A replaced need SHALL count as fulfilled. Restoring a removal or clear SHALL skip a need that counts as fulfilled, so it is reported as skipped, never as restored while staying hidden.

#### Scenario: Replaced needs count as fulfilled
- **WHEN** a need was replaced by a newer occurrence
- **THEN** the replaced need counts as fulfilled

#### Scenario: Restore skips a replaced need
- **WHEN** the removal of a replaced need is undone
- **THEN** the restore count does not include it and the need stays removed
