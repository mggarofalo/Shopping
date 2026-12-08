## MODIFIED Requirements

### Requirement: Home creation is journalled
Creation SHALL be journalled with its name and household and list UUIDs before saving. A creation SHALL be acknowledged when its result reaches the screen that started it, or when its home is deleted. A journalled creation SHALL never recreate a home that has a deletion record.

#### Scenario: Interrupted first local home
- **WHEN** the app is killed during local first-home creation and relaunched
- **THEN** `My Home` exists once, with the journalled IDs

#### Scenario: Pending account creation is resumed
- **WHEN** an account home named `My Home` was saved but not acknowledged, and the user then creates a home named `Cabin`
- **THEN** the pending `My Home` creation finishes with its original IDs and is acknowledged, and a new home named `Cabin` is created and opens

#### Scenario: Deleted home is not recreated
- **WHEN** a home whose creation is still journalled is deleted
- **THEN** the creation request is retired and a later `Create Home` makes new IDs
