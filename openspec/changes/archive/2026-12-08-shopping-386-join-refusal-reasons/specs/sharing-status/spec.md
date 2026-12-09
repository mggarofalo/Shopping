## MODIFIED Requirements

### Requirement: Invitation notices
The screen SHALL show one invitation notice for all invitations, chosen in the priority attention, joining, loading, ready: `Invitation needs attention` when any invitation failed or could not load, or the invitation inbox or an import reported a problem; otherwise no notice while any invitation is joining (including one only queued) or loading; otherwise `Invitation ready` when an invitation's home is ready. Each notice offers `Open invitation` under the rule in Notice actions.

#### Scenario: Failed invitation
- **WHEN** an invitation failed to join
- **THEN** the screen shows `Invitation needs attention` with `Open invitation`

#### Scenario: Inbox problem
- **WHEN** saved invitations could not be opened
- **THEN** `Invitation needs attention` shows `Saved invitations could not be opened. Your groceries are retained. Try reopening the app.`
