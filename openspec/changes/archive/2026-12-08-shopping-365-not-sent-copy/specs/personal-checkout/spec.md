## MODIFIED Requirements

### Requirement: Empty undo completion
An undo that restored nothing SHALL write no retraction and SHALL be marked complete at once, whatever the home's publication permission, including in a deleted home or under an earlier membership.

#### Scenario: Empty undo completion
- **WHEN** an undo restored nothing in a home that permits publication
- **THEN** it writes no retraction and is marked complete

#### Scenario: Empty undo in a deleted home
- **WHEN** an undo restored nothing after the home was deleted on this account
- **THEN** it writes no retraction and is marked complete
