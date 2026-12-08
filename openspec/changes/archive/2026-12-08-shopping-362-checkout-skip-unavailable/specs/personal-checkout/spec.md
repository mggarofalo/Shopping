## REMOVED Requirements

### Requirement: Preparation is all-or-nothing
**Reason**: One entry that can't be bought blocked every other entry (SHOPPING-362).
**Migration**: Replaced by "Preparation skips entries that can't be bought".

## ADDED Requirements

### Requirement: Preparation skips entries that can't be bought
Preparation SHALL skip, not capture, a chosen entry with unresolved purchase rules, one ineligible at the selected store, and one with neither a live request nor a notice; it stays in the cart untouched. Preparation SHALL fail, with the alert `Couldn’t update cart`, when an entry changed since the cart was read (`This cart entry changed. Review it and try again.`) or when every chosen entry is skipped, using the first skipped entry's message.

#### Scenario: One unavailable entry is skipped
- **WHEN** My cart shows `Milk` and `Bread`, and the household removed the `Bread` request while nobody purchased it
- **THEN** tapping `Check out (2)` opens the `Check out` sheet with only `Milk` captured, and `Bread` stays in the cart

#### Scenario: Nothing can be bought
- **WHEN** the only entry, `Bread`, has neither a live request nor a notice
- **THEN** no sheet opens and the alert reads `This item is no longer available. Your saved cart is retained.`

#### Scenario: Stale entry
- **WHEN** the Watch changed `Eggs` from quantity 2 to 3 just before the user taps `Check out (3)` on iPhone
- **THEN** no sheet opens and the alert `Couldn’t update cart` reads `This cart entry changed. Review it and try again.`

### Requirement: Check out sheet names skipped entries
When preparation skipped entries, the `Check out` sheet SHALL show, after the captured rows, `Not included: <titles>. They can't be bought now and stay in your cart.`, with the titles in cart order separated by commas. The first line's count SHALL count only captured entries.

#### Scenario: Skipped entries are named
- **WHEN** no store is selected, the user taps `Check out (2)` and `Bread` can't be bought
- **THEN** the sheet shows `1 items · All stores`, the row `Milk`, and `Not included: Bread. They can't be bought now and stay in your cart.`
