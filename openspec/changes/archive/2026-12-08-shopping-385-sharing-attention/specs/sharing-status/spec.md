## MODIFIED Requirements

### Requirement: Sharing section on Home details
Home details SHALL show a `Sharing` section with a passive label (`shopping.home.cloudStatus`) and `Sharing details` (`shopping.home.sharingStatus`), which opens the Sharing status screen for the home being viewed. The label SHALL read `Sharing needs attention` with an orange `exclamationmark.icloud` symbol for an attention notice on that screen (Notice severity), else `iCloud activity` for a progress notice or while iCloud imports, exports or sets up, else `iCloud`.

#### Scenario: Quota problem
- **WHEN** iCloud reports that storage is full
- **THEN** the Sharing section reads `Sharing needs attention`

#### Scenario: Benign notice
- **WHEN** the only notice is `Loading home` or `Saved changes waiting`
- **THEN** the Sharing section reads `iCloud activity`

#### Scenario: Ready invitation only
- **WHEN** the only notice is `Invitation ready`
- **THEN** the Sharing section reads `iCloud` or `iCloud activity`

#### Scenario: Read-only home
- **WHEN** the only notice is `Read-only home`
- **THEN** the Sharing section reads `iCloud` or `iCloud activity`

## ADDED Requirements

### Requirement: Notice severity
Each notice SHALL have one severity. Progress: `Loading home` and `Saved changes waiting`. Information: `iCloud unavailable` for a cached account, `Read-only home`, and invitation notices. Attention: every other notice, because something failed or the user must act.

#### Scenario: Cached account offline
- **WHEN** the app uses a cached account while offline and nothing else is wrong
- **THEN** the screen shows `iCloud unavailable` and the Sharing section does not read `Sharing needs attention`

#### Scenario: Choose a home
- **WHEN** the user must choose a home
- **THEN** the Sharing section reads `Sharing needs attention`
