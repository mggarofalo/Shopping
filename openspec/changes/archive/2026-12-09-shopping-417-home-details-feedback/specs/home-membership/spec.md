## ADDED Requirements

### Requirement: Command feedback beside the command
Home details SHALL show a command's progress (identifier `shopping.home.progress`, or `shopping.home.invitation.progress` for named-invitation commands) and its failure (identifier `shopping.home.error`) in the section holding the command's button: invitation link and named-invitation commands in Invitations, leaving in the Leave Home section, deletion in the deletion section, and member removal in Members. When that section is not shown, they SHALL appear in Members.

#### Scenario: Failed leave
- **WHEN** a member's `Leave Home` fails
- **THEN** the failure appears in the section with `Leave Home`, not at the bottom of the list

#### Scenario: Removal progress
- **WHEN** the owner confirms removing a member
- **THEN** `Checking membership…` and then `Updating membership…` appear in Members, not in the Sharing section
