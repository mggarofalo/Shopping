## MODIFIED Requirements

### Requirement: Presence is shown as Another shopper
Other shoppers SHALL see `In cart: Another shopper` on that grocery's Groceries row when exactly one other shopper's latest presence is not removed, and `In cart: N other shoppers` when N of them are. Among concurrent records from one shopper, a removed one SHALL win. A shopper SHALL never see their own presence. No shopper's name SHALL be shown.

#### Scenario: Partner carts an item
- **WHEN** another shopper adds `Bread` to their cart and the presence syncs
- **THEN** my `Bread` row reads `In cart: Another shopper`

#### Scenario: Two other shoppers
- **WHEN** two other shoppers each have `Bread` in their carts
- **THEN** my `Bread` row reads `In cart: 2 other shoppers`

#### Scenario: Partner removes it
- **WHEN** that shopper removes `Bread` from their cart and the presence syncs
- **THEN** my `Bread` row no longer mentions a cart
