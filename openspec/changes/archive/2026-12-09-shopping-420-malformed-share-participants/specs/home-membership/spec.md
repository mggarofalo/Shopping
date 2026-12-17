## MODIFIED Requirements

### Requirement: Unsupported shares are refused
The app SHALL accept a share only when it has no public permission and the current user is an accepted owner or private user whose role matches the store it was read from. Otherwise it SHALL keep the home's data and hide members and member actions. A share whose participant IDs are empty or repeated, or that has other than one owner, SHALL be refused the same way.

#### Scenario: Public permission
- **WHEN** a home's share has public read permission
- **THEN** Home details shows `This home’s access settings are not supported. Its groceries have been retained.` with `Check again`, and no members or member actions

#### Scenario: Two owners
- **WHEN** a share lists two owners
- **THEN** Home details shows `This home’s access settings are not supported. Its groceries have been retained.` with `Check again`, and no members or member actions
