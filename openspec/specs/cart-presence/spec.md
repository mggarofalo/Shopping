# cart-presence Specification

## Purpose

Covers the advisory household record that tells other shoppers a grocery is in someone's personal cart: what is published, when it is published, how it is shown on Groceries, and why it can never change a cart. The Watch's presence wording is in `watch-app`.

## Requirements

### Requirement: Presence records
Each grocery with cart activity SHALL have an immutable household presence record carrying the shopper ID, the cart quantity and whether the entry was removed, keyed by shopper, grocery and the edits it reflects. When the home blocks publication (for example it is read-only or lost), nothing SHALL be published and no error SHALL be shown; the record SHALL be published once access returns.

#### Scenario: Blocked home
- **WHEN** the shopper removes `Eggs` from the cart while the home is read-only
- **THEN** `Eggs` leaves the cart, no presence record is written and no error is shown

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

### Requirement: Presence is advisory only
Presence SHALL never authorise a cart change, and a missing or deleted presence record SHALL never remove anything from a cart.

#### Scenario: Presence does not uncart
- **WHEN** a presence record for my entry is deleted from the household
- **THEN** my entry stays in my cart

### Requirement: Presence records are never rewritten
When a presence record with the same key already exists, the app SHALL keep it if it matches the new record or the form an earlier app version wrote, and SHALL otherwise fail that grocery's publication, leaving the grocery pending.

#### Scenario: Conflicting record
- **WHEN** a synced presence record has the same key as mine but a different quantity
- **THEN** publication for that grocery fails with `Some cart records conflict. Your saved data has been retained.` and other groceries still publish

### Requirement: Presence is batched
After a cart command or checkout saves, presence SHALL be published in batches: the first changed grocery SHALL start a 2-second window that later changes do not extend, and every grocery changed by the end of the window SHALL publish together. A grocery that fails SHALL stay pending and retry on the next change or cart refresh, with no idle retry loop, and SHALL NOT block the others.

#### Scenario: Rapid edits
- **WHEN** the shopper changes three cart entries within one second
- **THEN** their presence records are published together about 2 seconds after the first change

#### Scenario: Continuous tapping
- **WHEN** the shopper changes a cart entry every half second for 5 seconds
- **THEN** the first batch is published 2 seconds after the first change, not after the last

### Requirement: Presence is recovered after relaunch
Presence publication SHALL depend only on the saved private cart. After relaunch, and whenever home access is refreshed, the app SHALL republish presence for every grocery with a recorded cart edit, so nothing is lost if the app was terminated during a batch window.

#### Scenario: Terminated before publication
- **WHEN** the app is terminated 1 second after the shopper adds `Eggs`, then relaunched
- **THEN** `Eggs` is in the cart and its presence is published after relaunch
