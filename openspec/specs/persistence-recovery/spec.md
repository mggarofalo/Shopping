# persistence-recovery Specification

## Purpose

Covers how the app opens its stores and recovers: launch modes, the loading and failure screens, store transitions, foreground refresh, persistent history for iCloud stores, sync status text, account changes and home-scoped editor drafts.

## Requirements

### Requirement: One store owner per launch
The app SHALL have one persistence owner that the app scene, Siri and App Intents all share. The device SHALL remember one launch mode under `shopping.deviceHomeMode`: `local`, `retainedLocal` or `account`. Every store SHALL track persistent history and use automatic lightweight migration.

#### Scenario: Local mode
- **WHEN** the device is in local mode
- **THEN** the app opens `Application Support/Shopping/Shopping.sqlite`

#### Scenario: Account stores
- **WHEN** the device is in account mode
- **THEN** the app opens an owner-private `Private.sqlite` and a participant-shared `Shared.sqlite` under `Application Support/ShoppingAccounts/<account binding>/`, both in container `iCloud.com.mggarofalo.shopping`

### Requirement: Launch mode survives older builds
With no saved launch mode, the app SHALL derive it from the older settings `shopping.personalCart.enabled` (account) and `shopping.homeAdoption.showRetainedLocal` (retained local), in that order. When the saved mode disagrees with those settings, the older settings SHALL win, because an older build changed them last. An unknown saved value from a newer build SHALL open local mode without overwriting it. Each save SHALL also write the older settings so a downgraded build opens the same home.

#### Scenario: Downgrade and upgrade
- **WHEN** an older build turned on `shopping.personalCart.enabled` after the current build saved `local`
- **THEN** the current build opens in account mode

### Requirement: Loading and failure screens
While stores open, the app SHALL show `Opening groceries…`. A store that fails to open SHALL show `Groceries unavailable` with `Your saved data was left unchanged. Try opening it again.`, a `Technical details` disclosure with the error, and `Retry`. The app SHALL NOT fall back to an empty or in-memory store, and SHALL NOT replace or alter the failed store's files.

#### Scenario: Corrupt store
- **WHEN** the local SQLite store cannot be opened
- **THEN** the recovery screen appears and the store file's bytes are unchanged

### Requirement: Store transitions retire the old screens first
Before switching stores (account switch, opening the retained local home, retry), the app SHALL retire the old presentation's command authority, close sharing and invitation screens, wait for the old views to disappear, and only then detach the old stores. Commands captured under the old presentation SHALL be refused.

#### Scenario: Command after switch
- **WHEN** a grocery edit captured in Home A is submitted after the user switched to Home B
- **THEN** the edit is refused and Home B is unchanged

### Requirement: Foreground refresh
When the app returns to the foreground with a home ready, it SHALL re-check replacement and deletion statuses, the iCloud account, invitations, leave statuses, home access, pending cart publications, persistent history and the home list, without resetting any data.

#### Scenario: Return to foreground
- **WHEN** the user returns to the app after another device changed the home
- **THEN** the app imports the change without reloading or clearing the open screen

### Requirement: Persistent history for iCloud stores
For account stores only, the app SHALL merge changes made by other authors into the visible data and save its history checkpoint only after the merge. It SHALL run on launch, on foreground, on remote-change notifications, and after successful CloudKit import or export events while a need reconciliation is pending. An expired token SHALL trigger a full replay, and history SHALL never be purged. Local stores SHALL have no history consumer.

#### Scenario: History failure
- **WHEN** reading persistent history fails
- **THEN** the store is retired and the recovery screen appears

#### Scenario: Remote change
- **WHEN** CloudKit imports a grocery added on another device
- **THEN** the grocery appears on the open Groceries screen

### Requirement: iCloud sync status text
The app SHALL track CloudKit setup, import (download) and export (upload) events per store, publishing changes after 750 ms and failures immediately. Failures SHALL be classed as network, service, account, quota, permission, configuration or unknown, each with a fixed reason. The status message SHALL be the first that applies: a failure, work in progress, recent completed activity, earlier activity with no recorded end, or waiting.

#### Scenario: Working
- **WHEN** an export is in progress and nothing has failed
- **THEN** the status reads `iCloud is working. Changes are saved on this device.`

#### Scenario: Nothing yet
- **WHEN** no CloudKit activity has been recorded
- **THEN** the status reads `Waiting for iCloud activity. Saved data is available on this device.`

#### Scenario: Unfinished history
- **WHEN** the only recorded event has no end date
- **THEN** the status reads `Previous iCloud activity has no recorded completion. Saved data is available on this device.`

#### Scenario: Offline export
- **WHEN** an upload fails because the device is offline
- **THEN** the status reads `iCloud upload failed. iCloud is unreachable. Check this device’s internet connection; saved data remains available.`

### Requirement: Account changes keep data separate
When the iCloud account changes, signs out or becomes restricted, the app SHALL retire queued navigation, drop pending setup for the old account, and reopen stores for the new account or fail into the unavailable state. A temporary account or network failure SHALL keep the mounted home, cart and drafts. A different account SHALL never reuse another account's home selection, creation, conversion or replacement records.

#### Scenario: Network failure
- **WHEN** the account check fails because the network is down
- **THEN** the current home, cart and drafts stay open

### Requirement: Editor drafts are scoped to a home
Editor drafts SHALL be stored per home scope under `shopping.editorDraft.v1.<home namespace>.<editor>`. A draft left by a home switch SHALL remain for that home; a normally closed editor SHALL delete its draft. Finishing a parent draft SHALL also remove its child drafts, and a stale editor SHALL NOT save over or finish a newer draft.

#### Scenario: Switch while editing
- **WHEN** the user switches home while renaming a store and later returns to the first home
- **THEN** the rename draft is still there
