## MODIFIED Requirements

### Requirement: Select a home from the Homes sheet
Selecting a home row SHALL open that home and close the sheet. A failure SHALL leave the selection unchanged and show the app's written reason, or `Couldn’t open home. Try again.` when it has none. The sheet SHALL close itself when the open home it was shown over changes, or when no homes remain.

#### Scenario: Switch home
- **WHEN** the user selects another home in the Homes sheet
- **THEN** the sheet closes, the other home's groceries appear, and commands captured in the old home are refused

#### Scenario: Home held by an invitation
- **WHEN** the user selects a home whose invitation is still pending
- **THEN** it does not open, and the sheet shows `Finish loading and choosing this home in Home invitations before opening it.`

#### Scenario: Sheet errors
- **WHEN** opening an invitation or refreshing homes from the sheet fails
- **THEN** the sheet shows `Couldn’t open invitation. Try again.` or `Couldn’t check homes. Try again.`

### Requirement: Name a new account home
On every other root (waiting, choosing, unavailable or a home open), except on the local store, `Create Home` (identifier `shopping.home.create`) in the Homes sheet SHALL open a `New Home` sheet with a `Name` field (identifier `shopping.home.name`), `Cancel` and `Create`. `Create` SHALL be disabled while the trimmed name is empty or creation is running. On the local store with a home open, the Homes sheet SHALL NOT offer `Create Home`.

#### Scenario: Named home
- **WHEN** the user enters `Beach House` in `New Home` and taps `Create`
- **THEN** a home named `Beach House` is created, the sheet closes and the new home opens

#### Scenario: Blank name
- **WHEN** the `Name` field holds only spaces
- **THEN** `Create` is disabled

#### Scenario: Creation request already finished
- **WHEN** `Create` finds that the pending creation request it would finish has already finished or changed
- **THEN** the sheet stays open and shows `This creation request has already finished or changed. Check Your homes before creating another.`

#### Scenario: Other creation failure
- **WHEN** creating the home fails for a reason the app has no written explanation for
- **THEN** the sheet stays open and shows `Couldn’t create home. Try again.`
