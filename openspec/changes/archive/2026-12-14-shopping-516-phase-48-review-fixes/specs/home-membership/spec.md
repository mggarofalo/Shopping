## MODIFIED Requirements

### Requirement: Command feedback beside the command
Home details SHALL show a command's progress (identifier `shopping.home.progress`, or `shopping.home.invitation.progress` for named-invitation commands) and its failure (identifier `shopping.home.error`) in the section holding its button: invitation commands in Invitations, leaving in Leave Home, deletion in the deletion section, member removal in Members. If that section is hidden, they SHALL appear in Members. A named-invitation failure SHALL show on its invitation page or name sheet instead.

#### Scenario: Failed leave
- **WHEN** a member's `Leave Home` fails
- **THEN** the failure appears in the section with `Leave Home`, not at the bottom of the list

#### Scenario: Removal progress
- **WHEN** the owner confirms removing a member
- **THEN** `Checking membership…` and then `Updating membership…` appear in Members, not in the Sharing section

#### Scenario: Failed named invitation
- **WHEN** creating a named invitation from the name sheet fails
- **THEN** the failure shows on the name sheet and Home details shows no `shopping.home.error` for it
