## MODIFIED Requirements

### Requirement: Stale suggestions are discarded
A pending or shown suggestion SHALL be discarded when the item's normalised name changes or the user picks another category, and a late result or failure for an outdated request SHALL be ignored.

#### Scenario: Name changed while pending
- **WHEN** the user taps `Suggest` for `apples` and changes the name to `apple juice` before the result arrives
- **THEN** the result for `apples` is not shown

#### Scenario: Late failure after a name change
- **WHEN** the user taps `Suggest` for `apples`, changes the name to `apple juice`, and the request for `apples` then fails
- **THEN** the picker does not show `Choose a category manually or try again.`
