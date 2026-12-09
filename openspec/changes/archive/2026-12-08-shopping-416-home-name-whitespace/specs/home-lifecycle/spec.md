## MODIFIED Requirements

### Requirement: Distinct labels for homes with the same name
Homes whose names match, ignoring outer whitespace, the length of inner whitespace runs, case and diacritics, SHALL show a context after the name without changing the saved name. The context SHALL be the role when that role is unique in the group, otherwise a generated tag seeded by the household and list UUIDs. A home whose access is unresolved has no role text, so it SHALL always get a tag. Tags SHALL grow by one word until every title is unique, including against other homes' literal names.

#### Scenario: Owned and joined Home
- **WHEN** the user owns a home named `Home` and has joined another named `Home`
- **THEN** they appear as `Home · Owner` and `Home · Member`

#### Scenario: Two joined homes with the same name
- **WHEN** the user has joined two homes both named `Home`
- **THEN** each shows a two-word tag from a fixed 32-word list, such as `Home · Amber Pine`, and the tag is the same on every device

#### Scenario: Device-local home with the same name
- **WHEN** the device-local home and an owned iCloud home are both named `My Home`
- **THEN** they appear as `My Home · On This iPhone` and `My Home · Owner`

#### Scenario: Names differing only in inner spaces
- **WHEN** the user owns `My Home` and has joined `My  Home` (two spaces)
- **THEN** they appear as `My Home · Owner` and `My  Home · Member`
