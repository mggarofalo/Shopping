# sharing-status Specification

## Purpose

Covers the Sharing row on Home details and the Sharing status screen: its notices, their priority, and the bounded Check status action. Its wording never claims that changes reached other devices.

## Requirements

### Requirement: Sharing row on Home details
Home details SHALL show a `Sharing` section with a passive label: `Sharing needs attention` (orange warning cloud) when any non-invitation notice exists, `iCloud activity` while iCloud is working, and `iCloud` otherwise. It SHALL link to `Sharing details`.

#### Scenario: Quota problem
- **WHEN** iCloud reports that storage is full
- **THEN** the Sharing row reads `Sharing needs attention`

### Requirement: Sharing status screen
The `Sharing status` screen SHALL show `Recent activity` with the date of the last successful iCloud activity (only for a verified or cached account), a `Check status` button, and one section per notice with its title, message and, where it applies, `Open Settings`, `Homes` or `Open invitation`. A local-only home SHALL show no notices and no last activity. Notice title changes SHALL be announced to VoiceOver once. Wording SHALL NOT claim that changes reached other devices.

#### Scenario: Local home
- **WHEN** the device-local home is open
- **THEN** the screen shows no notices and no last activity

### Requirement: Account notices
The screen SHALL show `iCloud unavailable` (`Check your connection and try again.`) while using a cached account, `Check your iCloud account` (`Check your Apple Account in Settings.`) when the account is unavailable, and `iCloud account changed` (`Check status to load this account’s home.`) when it changed. An unavailable or changed account SHALL hide home and saved-work notices.

#### Scenario: Signed out
- **WHEN** the device is signed out of iCloud
- **THEN** the screen shows `Check your iCloud account` with `Open Settings` and no home notices

### Requirement: Home and invitation notices
The screen SHALL show one home notice when it applies: `Read-only home` (`Ask the owner for editing access.`), `Home unavailable`, `Home access needs checking`, `Choose a home` or `Loading home`. It SHALL show `Invitation ready` or `Invitation needs attention` for a pending invitation, with `Open invitation`.

#### Scenario: Read-only
- **WHEN** the member's access is read-only
- **THEN** the screen shows `Read-only home` with `Ask the owner for editing access.`

### Requirement: iCloud failure notice
The screen SHALL show at most one `iCloud needs attention` notice, for the most important failure in the order account, quota, permission, configuration, network, service, unknown. Network and service failures SHALL be suppressed while using a cached account, and permission failures while the home is unavailable.

#### Scenario: Quota and network together
- **WHEN** iCloud reports both a quota failure and a network failure
- **THEN** one notice reads `Free some iCloud storage to resume sharing.`

### Requirement: Saved work notices
The screen SHALL show `Couldn’t check saved changes` when the local check failed, otherwise `Saved changes need checking` when saved work is incomplete or `Saved changes waiting` when checkout or undo publications are pending. Work that is only held SHALL produce no notice. It SHALL also show `Couldn’t prepare sharing` and `Leaving home needs confirmation` when they apply.

#### Scenario: Pending checkout
- **WHEN** an offline checkout has not yet been published
- **THEN** the screen shows `Saved changes waiting`

### Requirement: Check status
`Check status` SHALL refresh the account, process invitations, refresh home access, replay pending publications and retry share associations, then re-read saved work. Only one check SHALL run at a time, and the wait SHALL be capped at 10 seconds. Opening the screen SHALL only read, without retrying. A check SHALL NOT schedule a CloudKit export.

#### Scenario: Slow check
- **WHEN** a check takes longer than 10 seconds
- **THEN** the screen says `The check took too long. Try again.`

#### Scenario: Check already running
- **WHEN** the user taps Check status while an earlier check is still finishing
- **THEN** the screen says `The previous check is still finishing. Try again shortly.`

#### Scenario: Check fails
- **WHEN** the check throws an error
- **THEN** the screen says `Couldn’t check status. Try again.`
