## MODIFIED Requirements

### Requirement: Invitations section for the owner
Home details SHALL show an `Invitations` section only while the latest membership read gives owner access (or, before the first read, the Homes list does) and members are shown. It SHALL list each non-terminal named invitation with its name and status, each pending participant with no named record, and an invite control. Contributors and read-only members SHALL NOT see the section.

#### Scenario: Owner
- **WHEN** the owner opens Home details on iOS 18
- **THEN** the section shows `Invite someone` (`shopping.home.invite`) and the footer `Each invitation is for one person.`

#### Scenario: Contributor
- **WHEN** a contributor opens Home details
- **THEN** there is no `Invitations` section and no `Invite someone` button

#### Scenario: iOS 17 owner
- **WHEN** an owner on iOS 17 opens Home details
- **THEN** the section shows `Inviting someone requires iOS 18 or later.` in place of `Invite someone`

### Requirement: Invitation page actions
Invitations SHALL be listed by record UUID; a record bound to a different share SHALL be left out. While an invitation is neither joined nor terminal, its page SHALL offer on iOS 18 one primary action: `Share invitation` or `Share again` when shareable; otherwise `Create invitation`, `Check invitation` or `Retry sharing preparation`, unless a cancellation is in progress.

#### Scenario: iOS 17
- **WHEN** the owner opens an invitation on iOS 17
- **THEN** the page says `Inviting someone requires iOS 18 or later.`

#### Scenario: Older invitation on iOS 17
- **WHEN** the owner taps `Continue invitation` on an older pending invitation on iOS 17
- **THEN** an alert titled `Inviting someone requires iOS 18 or later.` offers `OK`

#### Scenario: Interrupted preparation in Members
- **WHEN** sharing preparation was interrupted and no named invitation exists, or an older pending attempt is listed
- **THEN** Home details lists a pending row (`shopping.home.pendingInvitation`) reading `Sharing preparation interrupted`, with an `Invitation actions` menu offering `Retry sharing preparation`

#### Scenario: Remove a draft
- **WHEN** the owner taps `Remove draft` on an invitation with no link
- **THEN** the draft is discarded, its name becomes free to reuse, and the page closes

#### Scenario: Rename keeps the link
- **WHEN** the owner renames a bound invitation from `Ana` to `Ana Lee`
- **THEN** the same participant and link remain and the page title reads `Ana Lee`
