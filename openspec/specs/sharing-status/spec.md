# sharing-status Specification

## Purpose

Covers the Sharing section on Home details and the Sharing status screen: its notices, their order, and the bounded Check status action. Its wording never claims that changes reached other devices.

## Requirements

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

### Requirement: Sharing status screen
The `Sharing status` screen SHALL show a `Recent activity` section with the last successful iCloud activity in this account's stores (`shopping.sharing.lastActivity`) and a `Check status` button (`shopping.sharing.check`), then one section per notice (`shopping.sharing.notice.<id>`) with its title, its message when not empty, and its action. A local-only home SHALL show no notices and no last activity. Wording SHALL NOT claim that changes reached other devices.

#### Scenario: Invitation ready hidden by another invitation
- **WHEN** one invitation's home is ready and another invitation is still joining
- **THEN** no invitation notice is shown

#### Scenario: Local home
- **WHEN** the device-local home is open
- **THEN** the screen shows no notices and no last activity

#### Scenario: Last activity
- **WHEN** a verified account's store last exported at 9:41 AM on Dec 6, 2026
- **THEN** Recent activity shows that date and time, read by VoiceOver as `Last successful iCloud activity`

#### Scenario: Inspected home
- **WHEN** the screen is opened from the details of a home that is not the selected one
- **THEN** its home notice reflects that home's access

### Requirement: Notice order
Notices SHALL appear in the order account, home, invitation, iCloud failure, saved work (or local check), preparation, leaving.

#### Scenario: Notice order
- **WHEN** an account notice and an iCloud failure notice both apply
- **THEN** the account notice is listed first

### Requirement: Notice actions
A notice's action SHALL be `Open Settings` (`shopping.sharing.settings`), `Homes` (`shopping.sharing.homes`) or `Open invitation` (`shopping.sharing.invitation`). `Open invitation` SHALL open the first listed invitation that needs attention (a failed join or an import problem), else the first not being dismissed, and SHALL be hidden when neither exists; only an inbox problem with no listed invitation then has no action, and it shows its message.

#### Scenario: Open Settings
- **WHEN** the user taps `Open Settings`
- **THEN** the app's page in iPhone Settings opens

#### Scenario: Dismissed failed join
- **WHEN** a join the user asked to dismiss fails and stays listed
- **THEN** `Invitation needs attention` shows `Open invitation`, which opens that invitation

### Requirement: Open Settings hint
`Open Settings` SHALL have the hint `Opens this app’s settings. Apple Account settings are available from the main Settings screen.`

#### Scenario: Open Settings hint
- **WHEN** VoiceOver focuses `Open Settings`
- **THEN** it reads the hint `Opens this app’s settings. Apple Account settings are available from the main Settings screen.`

### Requirement: VoiceOver announcements
While the screen is visible, a change in the joined notice titles SHALL be announced once; the first set of titles, repeats of the same titles and a change to no notices SHALL NOT be announced. When a check finishes with a problem, the problem text SHALL be announced.

#### Scenario: New notice
- **WHEN** a quota failure appears while the screen is open
- **THEN** VoiceOver announces `iCloud needs attention` once

### Requirement: Account notices
The screen SHALL show one account notice when the account is cached, unavailable or changed. An unavailable or changed account SHALL hide the last activity and every home, invitation, iCloud and saved-work notice.

#### Scenario: Cached account
- **WHEN** the app is using a cached account
- **THEN** the screen shows `iCloud unavailable` with `Check your connection and try again.`

#### Scenario: Signed out
- **WHEN** the device is signed out of iCloud
- **THEN** the screen shows `Check your iCloud account` with `Check your Apple Account in Settings.`, `Open Settings`, and no home notices

#### Scenario: Account changed
- **WHEN** the iCloud account changed
- **THEN** the screen shows `iCloud account changed` with `Check status to load this account’s home.`

### Requirement: Home notices
The screen SHALL show at most one home notice, for a read-only, unavailable, unverified, unchosen or still-loading home. Available owner and contributor homes SHALL show none.

#### Scenario: Read-only
- **WHEN** the member's access is read-only
- **THEN** the screen shows `Read-only home` with `Ask the owner for editing access.`

#### Scenario: Unavailable
- **WHEN** the home cannot be opened
- **THEN** the screen shows `Home unavailable` with `Choose another home or check access.` and `Homes`

#### Scenario: Unverified
- **WHEN** the home's access or data is incomplete
- **THEN** the screen shows `Home access needs checking` with `Check status to try again.`

#### Scenario: No home chosen
- **WHEN** the user must choose a home
- **THEN** the screen shows `Choose a home` with `Homes`

#### Scenario: Loading
- **WHEN** the selected home has not arrived yet
- **THEN** the screen shows `Loading home` with `Check again in a moment.`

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

### Requirement: iCloud failure notice
The screen SHALL show at most one `iCloud needs attention` notice, for the most important failure across this account's stores in the order account, quota, permission, configuration, network, service, unknown. This cross-store order differs from the within-event order in cloud-sync-status. Network and service failures SHALL be suppressed while using a cached account, and permission failures while the home is unavailable.

#### Scenario: Quota and network together
- **WHEN** iCloud reports both a quota failure and a network failure
- **THEN** one notice reads `Free some iCloud storage to resume sharing.` with `Open Settings`

#### Scenario: Account failure
- **WHEN** iCloud reports an account failure
- **THEN** the notice reads `Check your Apple Account in Settings.` with `Open Settings`

#### Scenario: Permission failure
- **WHEN** iCloud reports a permission failure for an available home
- **THEN** the notice reads `Check your access to this home.` with `Homes`

#### Scenario: Configuration failure
- **WHEN** iCloud reports a configuration failure
- **THEN** the notice reads `Sharing is unavailable. Try again later.`

#### Scenario: Network failure
- **WHEN** a verified account's store reports a network failure
- **THEN** the notice reads `Check your internet connection and try again.`

#### Scenario: Service failure
- **WHEN** iCloud reports a service or unknown failure
- **THEN** the notice reads `Try again later.`

#### Scenario: Cached account offline
- **WHEN** the account is cached and the only failure is a network failure
- **THEN** the screen shows `iCloud unavailable` and no `iCloud needs attention`

### Requirement: Saved work notices
The screen SHALL show `Couldn’t check saved changes` (`Check status to retry.`) when resuming carts, discovering homes or reading saved work failed, hidden while a check problem is shown. Otherwise, when no pending operation is held, it SHALL show `Saved changes need checking` (`Check status to try again.`) for incomplete saved work, or `Saved changes waiting` (`Check status to retry.`) for pending checkout or undo publications when the held count is known to be zero.

#### Scenario: Pending checkout
- **WHEN** an offline checkout has not yet been published and none of it is held
- **THEN** the screen shows `Saved changes waiting`

#### Scenario: Held checkout
- **WHEN** a pending checkout is held because the home is read-only
- **THEN** the screen shows no saved-work notice

### Requirement: Unknown held count
While the held count is unknown, pending publications SHALL produce no `Saved changes waiting` notice. Held work SHALL produce no saved-work notice.

#### Scenario: Unknown held count
- **WHEN** checkouts are waiting to publish and the held count could not be read
- **THEN** no `Saved changes waiting` notice is shown

### Requirement: Preparation and leave notices
The screen SHALL show `Couldn’t prepare sharing` (`Check status to retry.`) when share association failed, and `Leaving home needs confirmation` with `Homes` when any leave for the account is unfinished, even one for another home.

#### Scenario: Unfinished leave
- **WHEN** a leave of another home is still being confirmed
- **THEN** the screen shows `Leaving home needs confirmation` with `Homes`

### Requirement: Check status
`Check status` SHALL refresh the account, process invitations, refresh home access, replay pending publications and retry share associations, then re-read saved work for the home. While it runs the button SHALL be disabled with the VoiceOver value `Checking`. Only one check SHALL run at a time, and the wait SHALL be capped at 10 seconds even if the work continues. A check SHALL NOT schedule a CloudKit export.

#### Scenario: Slow check
- **WHEN** a check takes longer than 10 seconds
- **THEN** the screen says `The check took too long. Try again.` under the button (`shopping.sharing.checkResult`)

#### Scenario: Check already running
- **WHEN** the user taps Check status while an earlier timed-out check is still finishing
- **THEN** the screen says `The previous check is still finishing. Try again shortly.`

#### Scenario: Check fails
- **WHEN** the check throws an error
- **THEN** the screen says `Couldn’t check status. Try again.` and the saved-work counts are cleared

#### Scenario: Check succeeds
- **WHEN** a check completes without error
- **THEN** no result text appears and the notices reflect the new reading

### Requirement: Opening the screen only reads
Opening the Sharing status screen SHALL re-read the home's saved work without refreshing the account, retrying invitations, access, publications or associations. This read SHALL show the same result texts as `Check status` when it overlaps a running check, fails or times out.

#### Scenario: Screen appears
- **WHEN** the user opens Sharing status
- **THEN** saved-work counts are re-read and no pending publication is retried

### Requirement: Notice severity
Each notice SHALL have one severity. Progress: `Loading home` and `Saved changes waiting`. Information: `iCloud unavailable` for a cached account, `Read-only home`, and invitation notices. Attention: every other notice, because something failed or the user must act.

#### Scenario: Cached account offline
- **WHEN** the app uses a cached account while offline and nothing else is wrong
- **THEN** the screen shows `iCloud unavailable` and the Sharing section does not read `Sharing needs attention`

#### Scenario: Choose a home
- **WHEN** the user must choose a home
- **THEN** the Sharing section reads `Sharing needs attention`
