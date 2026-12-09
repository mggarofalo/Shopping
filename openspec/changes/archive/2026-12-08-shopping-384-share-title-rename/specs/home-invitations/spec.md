## MODIFIED Requirements

### Requirement: One private share per home
An owner home SHALL be shared through one private CloudKit share, created only when an invitation first needs it and reused afterwards. Concurrent requests for the same home SHALL join one request. A new share SHALL have no public permission and SHALL be titled with the home name at creation. After the owner renames a shared home, its title SHALL be updated to the saved name without delaying or failing the rename.

#### Scenario: Second invitation
- **WHEN** the owner creates a second invitation for a home that is already shared
- **THEN** the existing share is reused and no second share is created

#### Scenario: Renamed after sharing
- **WHEN** the owner renames a shared home from `Home` to `Garofalo Home`
- **THEN** the share's title becomes `Garofalo Home`, and a new recipient sees `Joining Garofalo Home…`

#### Scenario: Contributor renames
- **WHEN** a contributor renames the shared home
- **THEN** the share's title is unchanged until the owner next renames it
