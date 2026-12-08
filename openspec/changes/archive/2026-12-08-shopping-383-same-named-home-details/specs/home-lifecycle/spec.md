## ADDED Requirements

### Requirement: Home details use the distinct label
When a home's name needs a context in the Homes list, its Home details SHALL use the same label, `<name> · <context>`, for the navigation title and for the `Leave` and `Delete` confirmation titles. The saved name and the rename field SHALL keep the plain name.

#### Scenario: Deleting one of two same-named homes
- **WHEN** the user owns `Home` and has joined another `Home`, and opens the owned one's details and taps `Delete Home`
- **THEN** the details are titled `Home · Owner` and the confirmation reads `Delete “Home · Owner”?`
