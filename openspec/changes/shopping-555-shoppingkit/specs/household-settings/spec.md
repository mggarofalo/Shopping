## ADDED Requirements

### Requirement: Category and people names are unique
Category names SHALL be unique ignoring case and surrounding spaces, and so SHALL people's names. No category SHALL be named `Uncategorized`. Adding or renaming to a name already in use SHALL be refused with a message naming the existing one.

#### Scenario: Duplicate category
- **WHEN** `Dairy` exists and I add a category named `dairy`
- **THEN** the addition is refused and I am told `Dairy` already exists

#### Scenario: Reserved name
- **WHEN** I add a category named `uncategorized`
- **THEN** the addition is refused
