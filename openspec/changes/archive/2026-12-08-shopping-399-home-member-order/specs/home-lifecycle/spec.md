## MODIFIED Requirements

### Requirement: Home discovery
Discovery SHALL list a household only when its UUID is set and unique, it has exactly one grocery list with a set and unique UUID that points back to it, and both are in the same store. Anything else, including duplicate identities or a list with no household, SHALL mark discovery incomplete and SHALL never be resolved by picking one. The Homes list SHALL be ordered by each home's shown title, localized and case-insensitive, with the object URI as tie-break.

#### Scenario: Incomplete import
- **WHEN** a shared household has arrived but its list has not
- **THEN** the household is not listed and discovery is incomplete

#### Scenario: Deleted home stays hidden
- **WHEN** a deleted home's records are still present in the store
- **THEN** discovery does not list it

#### Scenario: Homes in title order
- **WHEN** this account has `cabin`, `Beach` and `apartment`
- **THEN** Homes lists `apartment`, `Beach`, `cabin` on every device
