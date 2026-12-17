## MODIFIED Requirements

### Requirement: Unconfirmed removes
An unconfirmed Remove SHALL instead show as a grocery row marked unconfirmed (clock, `Cart update not yet confirmed`) with its controls disabled. When the grocery would not return to the list, the row SHALL stay in the cart, marked the same way with its controls disabled, until a read resolves it.

#### Scenario: Unconfirmed removes
- **WHEN** a Remove fails and the check read also fails
- **THEN** the grocery row shows the clock and `Cart update not yet confirmed`, with its controls disabled

#### Scenario: Unconfirmed remove with no list to return to
- **WHEN** a Remove of a cart row that would not return to the list fails and the check read also fails
- **THEN** the row stays in the cart with the clock and `Cart update not yet confirmed`, with its controls disabled, until a read shows whether it is still in the cart
