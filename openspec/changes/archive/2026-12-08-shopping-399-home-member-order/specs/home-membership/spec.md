## MODIFIED Requirements

### Requirement: Who is listed in Members
Removed participants SHALL be omitted, pending participants SHALL be listed under Invitations (participants whose acceptance is unknown stay in Members), and members SHALL be ordered owner first, then the current user, then by title compared localized and case-insensitively, with participant ID as tie-break.

#### Scenario: Who is listed in Members
- **WHEN** a participant's acceptance is unknown
- **THEN** it is listed in Members, not under Invitations

#### Scenario: Owner first
- **WHEN** a contributor `Amy` views a home owned by `Zed` with member `Bea`
- **THEN** Members lists `Zed`, then `Amy · You`, then `Bea`
