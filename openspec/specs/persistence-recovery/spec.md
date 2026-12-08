# persistence-recovery Specification

## Purpose

Covers how the iPhone app opens, switches and recovers its Core Data stores: the single persistence owner, store locations and options, the saved launch mode and how it survives older builds, launch order, account-store activation, the loading and failure screens, store transitions, the command writer, foreground refresh, persistent history for iCloud stores, account changes and the shipped model versions.

CloudKit sync observation is in cloud-sync-status and home-scoped editor drafts are in editor-drafts. Home creation, deletion, replacement, the device-local home's `Use iCloud` copy and the entry screens shown once a store is open (`Create a Home`, `Choose a Home`, `Home unavailable`, `Couldn’t load homes`) belong to home-lifecycle. The Watch's own store belongs to watch-app.

## Requirements

### Requirement: One persistence owner per process
The app SHALL create one persistence owner per process and share it between the app scene, Siri and App Intents. A Siri or App Intent request that arrives before the scene SHALL start the same store opening the scene would start, not a second one.

#### Scenario: Siri before the app is opened
- **WHEN** Siri adds a grocery while the app is not running and the user then opens the app
- **THEN** the app shows the store Siri opened, and the grocery is on the list

### Requirement: Store locations
In local and retained-local modes the app SHALL open one SQLite store with no CloudKit options; the primary local store is `Application Support/Shopping/Shopping.sqlite`. In account mode it SHALL open `Private.sqlite` (CloudKit private scope) and `Shared.sqlite` (shared scope) under `Application Support/ShoppingAccounts/<account binding>/`, in the container `iCloud.com.mggarofalo.shopping`.

#### Scenario: Local mode
- **WHEN** the device is in local mode
- **THEN** the app opens `Application Support/Shopping/Shopping.sqlite` without CloudKit

#### Scenario: Account mode
- **WHEN** the device is in account mode for an account whose binding is `<binding>`
- **THEN** the app opens `ShoppingAccounts/<binding>/Private.sqlite` with the private scope and `ShoppingAccounts/<binding>/Shared.sqlite` with the shared scope

#### Scenario: Malformed account binding
- **WHEN** the account binding is not 64 lowercase hexadecimal characters
- **THEN** opening fails with `The iCloud account could not be identified.`

### Requirement: Store options
Every store SHALL be added synchronously with persistent history tracking, remote-change notifications and automatic lightweight migration.

#### Scenario: Older model on disk
- **WHEN** a store saved by an earlier model version is opened
- **THEN** it is migrated in place without a prompt

### Requirement: Saved launch mode
The device SHALL save one launch mode under `shopping.deviceHomeMode`: `local`, `retainedLocal` or `account`. Each save SHALL also write the older settings `shopping.personalCart.enabled` (true only for `account`) and `shopping.homeAdoption.showRetainedLocal` (true only for `retainedLocal`), so a downgraded build opens the same home. Leaving the retained-local route SHALL save `local` only when the saved mode is `retainedLocal`.

#### Scenario: Fresh install
- **WHEN** no launch mode and neither older setting is saved
- **THEN** the app opens in local mode and saves `local`, then, if the local store is empty and an iCloud account is available, switches to account mode as described in home-lifecycle

#### Scenario: Saving account mode
- **WHEN** the app saves `account`
- **THEN** `shopping.personalCart.enabled` is true and `shopping.homeAdoption.showRetainedLocal` is false

#### Scenario: Leaving the retained route in account mode
- **WHEN** the saved mode is `account` and the app leaves the retained-local route
- **THEN** the saved mode stays `account`

### Requirement: Launch mode survives older builds
With no saved launch mode, the app SHALL derive it from the older settings: `account` when `shopping.personalCart.enabled` is true, else `retainedLocal` when `shopping.homeAdoption.showRetainedLocal` is true, else `local`, and save it. When a saved mode disagrees with the older settings, the older settings SHALL win and be saved, because an older build changed them last. An unknown saved value SHALL open local mode without being overwritten.

#### Scenario: Older build connected an account
- **WHEN** the current build saved `local` and an older build then set `shopping.personalCart.enabled`
- **THEN** the current build opens in account mode and saves `account`

#### Scenario: Older build set both settings
- **WHEN** an older build left both older settings true
- **THEN** the app opens in account mode

#### Scenario: Newer build's value
- **WHEN** `shopping.deviceHomeMode` holds a value this build does not know
- **THEN** the app opens in local mode and the saved value is unchanged

### Requirement: Launch order
On launch the app SHALL restore a saved `account` mode before opening anything, and SHALL mount a saved `retainedLocal` route only after reading and validating the device-local home record. It SHALL prepare the invitation inbox before opening stores, then open the account stores in account mode or the local or retained-local store otherwise. A home whose creation was interrupted is finished as described in home-lifecycle.

#### Scenario: Retained route with a valid record
- **WHEN** the saved mode is `retainedLocal` and the device-local home record validates
- **THEN** the app opens that device-local store and selects its home

#### Scenario: Retained route whose home was deleted
- **WHEN** the saved mode is `retainedLocal` but no device-local home record exists
- **THEN** the app leaves the retained route, saves `local` and opens the primary local store

#### Scenario: Retained record fails validation
- **WHEN** the saved device-local home record cannot be read or no longer matches its store
- **THEN** the app shows `Groceries unavailable`, and `Retry` repeats the validation

### Requirement: Older pending imports are reopened, not imported
When an older build saved only a source path under `shopping.personalCart.pendingImport` and this account has no adoption record, opening account mode SHALL check that the path is a SQLite store with a valid store UUID, save `local`, and open that store as the local home. A path alone SHALL never authorise copying into an account. The saved path SHALL be cleared only when the app enters account mode with an activated account store.

#### Scenario: Pending import from an older build
- **WHEN** an older build left `shopping.personalCart.pendingImport` pointing at a valid store and the user has never approved this account
- **THEN** the app opens that store locally and copies nothing into iCloud

#### Scenario: Pending import path is not a store
- **WHEN** the saved path has no valid store UUID
- **THEN** the app shows `Groceries unavailable`

### Requirement: Account store activation is safe to resume
Opening account mode SHALL finish an approved import that was interrupted and SHALL NOT open a blank account store in its place. An unverified adoption record SHALL require a verified, not cached, account. Activation SHALL never overwrite an existing account store or a source already imported for another account; a refused activation SHALL leave existing data unchanged and show `Groceries unavailable` with the reason under `Technical details`.

#### Scenario: Relaunch after an interrupted import
- **WHEN** the app was quit after saving an approved import but before copying the store
- **THEN** the next launch finishes the copy from the same source before opening the account stores

#### Scenario: Copy of the device-local home cannot be verified
- **WHEN** an approved copy of the device-local home is resumed and its copied groceries fail verification
- **THEN** activation fails with `The copied groceries could not be verified. Your original home has been retained and has not been replaced.`

#### Scenario: Copy source changed
- **WHEN** an unverified copy record of the device-local home exists and its source is missing, unidentifiable or changed
- **THEN** activation fails with `The original home could not be identified. Your groceries have not been replaced.`, not the import messages below

#### Scenario: Missing source
- **WHEN** an approved import's source store is missing and no copy record exists
- **THEN** activation fails with `The local grocery store is unavailable. It has not been replaced.`

#### Scenario: Unidentifiable source
- **WHEN** the source store has no valid store UUID and no copy record exists
- **THEN** activation fails with `The local grocery store could not be identified safely.`

#### Scenario: Source with cloud metadata
- **WHEN** the source store carries account or CloudKit metadata
- **THEN** activation fails with `This store has account or cloud metadata and cannot be imported as unowned local groceries.`

#### Scenario: Source imported for another account
- **WHEN** the source was already imported for a different account
- **THEN** activation fails with `These local groceries were already assigned to another account.`

#### Scenario: Account already has stores
- **WHEN** a new import is approved and this account already has `Private.sqlite` or `Shared.sqlite`
- **THEN** activation fails with `This account already has local data. Import cannot overwrite it.`

#### Scenario: Another account's store
- **WHEN** `Private.sqlite` in this account's folder records a different account, or does not match its saved import
- **THEN** activation fails with `The account store does not match its saved activation. Existing data is retained.`

#### Scenario: Unverifiable ledger
- **WHEN** the import ledger is unreadable, has two imports for this account, or an imported store has no ledger entry
- **THEN** activation fails with `The saved activation could not be verified. Existing data is retained.`

### Requirement: Account stores open only for the verified account
Opening account mode SHALL read the current iCloud account and SHALL fail with `Your iCloud account changed. Reconnect before opening a personal cart.` if the account changes before the stores are shown. A saved account binding SHALL let the stores open while the account check cannot reach iCloud. With no usable account, opening SHALL fail into the account failure screen, and the saved launch mode SHALL stay `account` until the user opens the device-local home.

#### Scenario: Offline launch with a saved account
- **WHEN** the device is offline at launch in account mode and the account binding was saved earlier
- **THEN** the account stores open with the saved account

#### Scenario: Signed out of iCloud
- **WHEN** the device is in account mode and the user has signed out of iCloud
- **THEN** the app shows `iCloud account unavailable` with `Sign in to iCloud in iPhone Settings, then try again. Your saved data was left unchanged.`

### Requirement: Loading screen
While stores open or switch, the app SHALL show a progress indicator labelled `Opening groceries…` with accessibility identifier `shopping.persistence.loading`, and SHALL NOT show empty grocery, catalog or home screens.

#### Scenario: Slow store
- **WHEN** opening the store takes several seconds
- **THEN** `Opening groceries…` is shown and no empty-list text appears

### Requirement: Store failure screen
When a store, the model, a launch record or account activation fails, the app SHALL show `Groceries unavailable`, `Your saved data was left unchanged. Try opening it again.` (identifier `shopping.persistence.description`), a `Technical details` disclosure with the error's description, and `Retry` (identifier `shopping.persistence.retry`). A store that fails to load SHALL be described as `The persistent store could not be loaded: <reason>`.

#### Scenario: Unopenable store
- **WHEN** the local SQLite store cannot be opened
- **THEN** the failure screen appears with `The persistent store could not be loaded:` followed by the reason under `Technical details`

### Requirement: Failed stores are never replaced
The app SHALL fail when any configured store fails to load, even if another loads. It SHALL NOT fall back to an empty or in-memory store, and SHALL NOT replace or alter the failed store's files.

#### Scenario: Corrupt store
- **WHEN** the local store cannot be opened
- **THEN** the store file's bytes are unchanged

#### Scenario: One of two stores fails
- **WHEN** the first configured store fails and the second would load
- **THEN** the failure screen appears

### Requirement: Retry
`Retry` SHALL reopen in the saved mode through a store transition: in account mode it SHALL reopen the account stores; with a saved retained-local route whose record has not been validated, it SHALL repeat the launch validation; otherwise it SHALL reload the current local store.

#### Scenario: Retry after the account returns
- **WHEN** the failure screen shows because iCloud was unavailable, the user signs in and taps `Retry`
- **THEN** the account stores open

### Requirement: Store transitions retire the old screens first
Before switching stores (account change, opening the device-local home, connecting back to the account, entering account mode, retry, or failing after a mounted store breaks), the app SHALL retire the current presentation's command authority, clear sharing-status checks, leave and deletion status (including a deletion error and a running deletion) and the starter replacement offer, detach invitations from the account and show `Opening groceries…`.

#### Scenario: Busy writer during a switch
- **WHEN** an account switch starts while sync holds the store writer
- **THEN** the app stays responsive and shows `Opening groceries…` until the old store detaches

#### Scenario: Detach clears per-store state
- **WHEN** the old stores detach
- **THEN** their CloudKit sync observations, history processing and pending share-association count are cleared

### Requirement: Old stores detach last
Old stores SHALL detach only after the old views disappear and pending device-local store work finishes.

#### Scenario: Old stores detach last
- **WHEN** a device-local store save is pending when the app switches to account mode
- **THEN** the old store detaches only after that save finishes and the old views are gone

### Requirement: Commands from a retired screen are refused
A command captured under a retired presentation SHALL be refused with `Your home or account changed. Reopen this action in its original home.` and SHALL write nothing.

#### Scenario: Command after a switch
- **WHEN** a grocery edit captured in Home A is submitted after the stores switched to Home B
- **THEN** the edit fails with `Your home or account changed. Reopen this action in its original home.` and neither home changes

### Requirement: One serial command writer
Commands SHALL write through one serial background context with transaction author `app.commands` that refuses conflicting saves; the visible context SHALL merge saved changes automatically, preferring in-memory values. Before each save the app SHALL validate home deletion, home effects, personal-cart records and store permissions, and a failed validation or save SHALL roll back the whole command.

#### Scenario: Validation fails mid-command
- **WHEN** one object in a multi-object command fails validation
- **THEN** none of the command's changes are saved

### Requirement: iCloud store permissions
In account mode an insert SHALL require a store that accepts changes, and an update or delete SHALL require CloudKit permission for that record. A cached object SHALL NOT count as evidence that a revoked or read-only share is still writable.

#### Scenario: Read-only shared home
- **WHEN** a shopper with read-only access to a shared home edits one of its groceries
- **THEN** the save is refused and nothing in the command is written

### Requirement: Foreground refresh
When the app becomes active with a store open and no transition running, it SHALL, without resetting data, re-read deletion statuses, check invitations, refresh the personal cart, process history, rediscover homes and retry share associations.

#### Scenario: Return to foreground
- **WHEN** the user returns to the app after another device added a grocery to the open home
- **THEN** the grocery appears without the screen reloading or drafts being cleared

#### Scenario: Old account's navigation cannot be retired
- **WHEN** the foreground refresh cannot retire invitation navigation bound to a previous account
- **THEN** the app shows `Groceries unavailable`

### Requirement: Account refresh on foreground
When an iCloud account check has been set up (in account mode, and in local mode after invitation setup started), it SHALL also refresh the iCloud account and rebind invitations. Leave statuses, home access and pending cart publications SHALL be refreshed in either case. `Check Again` on home entry screens SHALL do the same.

#### Scenario: Account refresh on foreground
- **WHEN** the app is in local mode after invitation setup started and returns to the foreground
- **THEN** it refreshes the iCloud account and rebinds invitations

### Requirement: Replacement recovery on foreground
It SHALL read starter replacement recovery once per verified account: after one successful read for that account it SHALL skip it, a failed read SHALL be retried next time, and with no verified account or while a replacement runs it SHALL skip it.

#### Scenario: Replacement recovery on foreground
- **WHEN** a replacement-recovery read succeeded for the verified account and the app returns to the foreground
- **THEN** the replacement journal is not read again

### Requirement: Persistent history for iCloud stores
For account stores only, the app SHALL process history per store: merge transactions not written by `app.commands` into the visible context, then save that store's checkpoint beside the store. It SHALL run after stores open, on foreground, on remote-change notifications, and after a successful CloudKit import or export while a need reconciliation is pending. Overlapping requests SHALL share one pass. History SHALL never be purged. Local stores SHALL have no history processing.

#### Scenario: Remote change
- **WHEN** CloudKit imports a grocery added on another device
- **THEN** the grocery appears on the open Groceries screen

#### Scenario: Two triggers at once
- **WHEN** a remote-change notification arrives while a history pass is running
- **THEN** both callers wait for the running pass, which repeats once to include the new change

### Requirement: History checkpoints replay rather than skip
An expired checkpoint, or one that cannot be read, SHALL cause a full replay of that store's history. A checkpoint SHALL be saved only after its transactions are merged, so a failed save replays the same transactions on the next pass. Any history failure SHALL retire the open stores into `Groceries unavailable`. An account failure in the work that follows a history pass (below) SHALL count as a history failure; a home-discovery failure SHALL NOT.

#### Scenario: Checkpoint save fails
- **WHEN** saving the checkpoint fails after a merge
- **THEN** no checkpoint is saved and the next pass merges the same transactions again

#### Scenario: History failure
- **WHEN** reading or checkpointing persistent history fails for the open stores
- **THEN** the stores are retired and `Groceries unavailable` appears

### Requirement: Work after a history pass
After each history pass the app SHALL rediscover homes and refresh the personal cart; if that rediscovery fails, the stores SHALL stay open and, as for any discovery failure, the waiting screen SHALL show `Couldn’t load homes`. When the imported transactions change anything other than home-access records, it SHALL also re-read home access and resume pending cart work.

#### Scenario: Imported cart change
- **WHEN** a history pass imports a household cart change from another device
- **THEN** the app re-reads home access and resumes pending cart publications

#### Scenario: Rediscovery fails after a history pass
- **WHEN** a history pass succeeds and the home rediscovery that follows it fails
- **THEN** the stores stay open, `Groceries unavailable` does not appear, and the waiting screen shows `Couldn’t load homes`

### Requirement: Account changes keep data separate
When the iCloud account changes, signs out or becomes restricted, the app SHALL retire automatic invitation opening bound to the old account and drop any local-home copy preparation or copy selection made for it. In account mode it SHALL reopen stores for the current account through a store transition, or, if no account can be read, retire the stores into the account failure screen. Another account SHALL never reuse the old account's home selection, creation, conversion or replacement records.

#### Scenario: Different account signs in
- **WHEN** another iCloud account becomes current while account stores are open
- **THEN** the app shows `Opening groceries…` and opens that account's stores, without the previous account's selected home

#### Scenario: Signed out while open
- **WHEN** the user signs out of iCloud while account stores are open
- **THEN** the stores are retired and `iCloud account unavailable` appears

### Requirement: Same-account and temporary account events keep the home
An account status notification for the same account, or a temporary account or network failure while a saved account binding exists, SHALL keep the mounted home, cart, pending checkout and drafts. The exceptions are in shopper-account: an answer with a default or empty record name, or a same-account binding that cannot be saved, stops the session and closes the stores into `Groceries unavailable`.

#### Scenario: Network failure
- **WHEN** the account check fails because the network is down
- **THEN** the current home, cart and drafts stay open

#### Scenario: Same account notification
- **WHEN** iCloud posts an account-status notification and the same account is still signed in
- **THEN** the mounted home, cart and drafts stay open

### Requirement: Shipped model versions are retained
The model bundle SHALL keep `ShoppingV1` through `ShoppingV7`, with `ShoppingV7` (identifier `ShoppingSchemaV7`) current. Every relationship SHALL be optional, unordered, have an inverse and use the nullify delete rule, and no entity SHALL have uniqueness constraints. A store written by `ShoppingV1` SHALL open under the current model with its needs, one-time details and Recently cleared recovery intact.

#### Scenario: Version 1 store
- **WHEN** a store saved by the first release is opened
- **THEN** it migrates automatically and its cleared one-time grocery can still be restored

### Requirement: Account failure screen
When opening or keeping account mode fails because the iCloud account is signed out, restricted, unavailable or changed, the app SHALL show `iCloud account unavailable` with account guidance (identifier `shopping.persistence.description`), `Technical details` and `Retry`. A signed-out account SHALL read `Sign in to iCloud in iPhone Settings, then try again. Your saved data was left unchanged.`

#### Scenario: Restricted account
- **WHEN** opening account mode fails because the account is restricted
- **THEN** the app shows `iCloud account unavailable` with `This iPhone can’t use its iCloud account. Your saved data was left unchanged.`

### Requirement: Account failure opens the device-local home
When the account failure screen is shown and this device keeps a device-local home, the screen SHALL offer `Open <home name>` (identifier `shopping.persistence.openDeviceHome`). It SHALL open that home without any account and save it as the launch route, so a relaunch opens it.

#### Scenario: Signed out with a kept home
- **WHEN** the user signed out of iCloud, kept `Original home` on this iPhone and taps `Open Original home`
- **THEN** `Original home` opens without a personal cart, and a relaunch opens it again
