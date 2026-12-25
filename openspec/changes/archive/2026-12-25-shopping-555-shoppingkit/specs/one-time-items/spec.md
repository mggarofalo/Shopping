## ADDED Requirements

### Requirement: Removing a one-time item discards it
Removing a one-time item from the list SHALL discard it, because it has no place in the catalog to return to. Undo SHALL bring it back onto the list as it was.

#### Scenario: Removed and undone
- **WHEN** I remove the one-time item `Birthday candles` from the list and then undo
- **THEN** after the removal it exists nowhere in the app, and after the undo it is on the list again
