## MODIFIED Requirements

### Requirement: Notice actions
A notice's action SHALL be `Open Settings` (`shopping.sharing.settings`), `Homes` (`shopping.sharing.homes`) or `Open invitation` (`shopping.sharing.invitation`). `Open invitation` SHALL open the first listed invitation that needs attention (a failed join or an import problem), else the first not being dismissed, and SHALL be hidden when neither exists; only an inbox problem with no listed invitation then has no action, and it shows its message.

#### Scenario: Open Settings
- **WHEN** the user taps `Open Settings`
- **THEN** the app's page in iPhone Settings opens

#### Scenario: Dismissed failed join
- **WHEN** a join the user asked to dismiss fails and stays listed
- **THEN** `Invitation needs attention` shows `Open invitation`, which opens that invitation

### Requirement: Invitation notices
The screen SHALL show one invitation notice for all invitations, chosen in the priority attention, joining, loading, ready: `Invitation needs attention` when a listed invitation failed or could not load, or the invitation inbox reported a problem; otherwise no notice while any invitation is joining (including one only queued) or loading; otherwise `Invitation ready` when an invitation's home is ready. Each notice offers `Open invitation` under the rule in Notice actions.

#### Scenario: Failed invitation
- **WHEN** an invitation failed to join
- **THEN** the screen shows `Invitation needs attention` with `Open invitation`

#### Scenario: Inbox problem
- **WHEN** saved invitations could not be opened
- **THEN** `Invitation needs attention` shows `Saved invitations could not be opened. Your groceries are retained. Try reopening the app.`

#### Scenario: Import problem of an unlisted invitation
- **WHEN** an import problem was recorded for an invitation that is no longer listed
- **THEN** the screen shows no `Invitation needs attention` for it
