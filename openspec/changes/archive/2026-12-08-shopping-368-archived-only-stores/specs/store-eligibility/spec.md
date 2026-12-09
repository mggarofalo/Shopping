## MODIFIED Requirements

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
