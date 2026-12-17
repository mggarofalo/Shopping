## MODIFIED Requirements

### Requirement: Saved cart home names
A saved cart SHALL be named by its home's current name when exactly one valid home root and list match it, even while a deletion of that home is recorded but unfinished. Otherwise deletion records SHALL be checked: the recorded home name when exactly one record matches, and `Saved Home` when more than one matches or the recorded name is blank.

#### Scenario: Deleted home
- **WHEN** the owner deleted `Beach House`, where I still have saved cart entries
- **THEN** its saved cart is labelled `Beach House`

#### Scenario: Deletion recorded but unfinished
- **WHEN** a deletion of `Beach House` is recorded but the home still exists and was renamed `Lake House`
- **THEN** its saved cart is labelled `Lake House`

#### Scenario: Unresolvable home
- **WHEN** a saved cart's home and deletion record are both unavailable on this device
- **THEN** its saved cart is labelled `Saved Home`

#### Scenario: Two homes with one name
- **WHEN** I own a home named `Home` and am a member of another home named `Home`
- **THEN** their saved carts are labelled `Home · Owner` and `Home · Member`

### Requirement: Saved cart names without a deletion record
With no valid live home and no matching deletion record, a saved cart SHALL be named `Saved Home`. Same-name labels follow home-lifecycle; an unresolved `Saved Home` gets a generated tag. Names SHALL be resolved against all known homes, so the same cart always gets the same label.

#### Scenario: Saved cart names without a deletion record
- **WHEN** no deletion record matches and exactly one valid home root and list match
- **THEN** the saved cart is labelled with the home's current name
