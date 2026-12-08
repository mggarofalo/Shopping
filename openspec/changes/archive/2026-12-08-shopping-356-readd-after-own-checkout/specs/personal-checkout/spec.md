## MODIFIED Requirements

### Requirement: Requesting a purchased item again
Re-adding a catalog item whose grocery was purchased and published SHALL create a replacement grocery with a new identity that records the grocery it replaces, inheriting neither the old receipt nor the old cart entry.

#### Scenario: Request re-added after a published purchase
- **WHEN** `Granola` was checked out and published, and someone adds `Granola` again
- **THEN** a new `Granola` grocery appears on the list and My cart does not contain it

#### Scenario: Re-added before publication
- **WHEN** the shopper checks out `Granola` offline and then adds `Granola` again from the catalog
- **THEN** a new `Granola` grocery appears on the list, and the later receipt fulfils only the old one

#### Scenario: Re-added while publication is held
- **WHEN** the shopper's checkout of `Granola` is held because their access is not yet verified, and they tap `Add to list` on `Granola` in Catalog
- **THEN** the same `Granola` grocery returns to their Groceries list, and the later receipt does not fulfil it

### Requirement: Re-adding before publication
When the shopper's own checkout of it is not yet published but may still be published (for example offline, or in an unshared owner home), re-adding SHALL also create a replacement grocery. While that checkout's publication is held, the old grocery is still active for the household, so re-adding SHALL renew it with new demand: it returns to the shopper's Groceries list, keeps its identity, and the held checkout's later receipt SHALL NOT fulfil it.

#### Scenario: Re-adding before publication
- **WHEN** the shopper checks out offline in an unshared home and re-adds the item
- **THEN** a replacement grocery is created

#### Scenario: Suggestion while publication is held
- **WHEN** the shopper's held checkout covers `Milk` and they pick `Milk` from the suggestions in `Add to Groceries`
- **THEN** `Milk` returns to their Groceries list as the same grocery, and no second `Milk` grocery is created
