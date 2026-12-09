## MODIFIED Requirements

### Requirement: Unconfirmed removes
An unconfirmed Remove SHALL instead show as a grocery row marked unconfirmed (clock, `Cart update not yet confirmed`), or no row when the grocery would not return to the list, with its controls disabled.

#### Scenario: Unconfirmed removes
- **WHEN** a Remove fails and the check read also fails
- **THEN** the grocery row shows the clock and `Cart update not yet confirmed`, with its controls disabled
