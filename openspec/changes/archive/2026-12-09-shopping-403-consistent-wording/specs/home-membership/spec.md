## MODIFIED Requirements

### Requirement: Membership error messages
The CloudKit messages above and the membership errors in this and the next requirement SHALL also be used for home deletion (home-lifecycle). Membership errors SHALL read: `Enter a name for the person you’re inviting.` (no invitation name); `Only this home’s owner can manage invitations.`; `Your home or iCloud account changed. Return to the original home to continue.`; `Inviting someone requires iOS 18 or later.`; `Sharing is not ready yet. Check again before inviting someone.`

#### Scenario: Sharing not ready
- **WHEN** an invitation command finds that sharing is not ready
- **THEN** the error reads `Sharing is not ready yet. Check again before inviting someone.`
