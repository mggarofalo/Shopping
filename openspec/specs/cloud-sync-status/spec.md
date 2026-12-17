# cloud-sync-status Specification

## Purpose

Covers how the app observes CloudKit mirroring for its open stores: which events it records, how recorded and live events combine, when changes are published, how failures are classed and the combined status text. The iPhone and the Watch share this observation. How the iPhone presents it in `Sharing details` belongs to sharing-status; the Watch's sync details belong to watch-sync.

## Requirements

### Requirement: Events are observed per store and operation
The app SHALL record CloudKit setup, import (download) and export (upload) events separately for each store and operation, only from the container it currently has open. Events from any other container, or from a container that has been detached, SHALL be ignored. Detaching SHALL clear every observation.

#### Scenario: Event from a detached container
- **WHEN** a CloudKit event arrives from a container the app detached during an account switch
- **THEN** the status is unchanged

#### Scenario: Failure on one store
- **WHEN** an upload fails for the shared store and an upload succeeds for the private store
- **THEN** the shared store's upload still reports its failure

### Requirement: Recorded events never claim live work
On attach the app SHALL read up to the 200 most recently started recorded events. A recorded event with no end SHALL count as unfinished earlier activity, never as work in progress. A live observation of an event SHALL take precedence over the recorded copy of the same event, and a newer completion SHALL NOT end a different live event. An event that ends without success SHALL record a failure.

#### Scenario: Unfinished recorded event
- **WHEN** the only event read on attach has a start date and no end date
- **THEN** the status reports unfinished earlier activity, not work in progress

#### Scenario: Recorded copy arrives after the live result
- **WHEN** a live notification reports an export failed and the recorded copy of the same event then reads as successful
- **THEN** the export still reports its failure

### Requirement: Publication timing
Changes SHALL be published 750 ms after the last event, coalescing a burst into one update. While any store and operation's latest completion is a failure, every change, including a later start or success, SHALL be published immediately. The events read when monitoring starts SHALL be published as one update.

#### Scenario: Burst of activity
- **WHEN** several sync events arrive within 750 ms and none fails
- **THEN** the status is published once

#### Scenario: Failure
- **WHEN** an event fails
- **THEN** the status is published without waiting

### Requirement: Failure classes
A failed event SHALL be classed from its CloudKit error, its underlying errors (up to five levels) and its per-item partial errors as network, service, account, quota, permission, configuration or unknown. Mixed partial errors within one event SHALL resolve in the order account, quota, permission, configuration, network, service, the same ranking `Sharing details` uses across stores.

#### Scenario: Network
- **WHEN** an event fails with network unavailable or network failure
- **THEN** the reason is `iCloud is unreachable. Check this device’s internet connection; saved data remains available.`

#### Scenario: Service
- **WHEN** an event fails with service unavailable, request rate limited or zone busy
- **THEN** the reason is `iCloud is temporarily unavailable. Saved changes will retry automatically.`

#### Scenario: Account
- **WHEN** an event fails because the user is not authenticated
- **THEN** the reason is `iCloud requires attention. Check your Apple Account in Settings.`

#### Scenario: Quota
- **WHEN** an event fails with quota exceeded
- **THEN** the reason is `iCloud storage is full. Free some iCloud space to resume syncing.`

#### Scenario: Permission
- **WHEN** an event fails with a permission failure
- **THEN** the reason is `iCloud denied access. Check your account and household access.`

#### Scenario: Configuration
- **WHEN** an event fails with bad container, missing entitlement, invalid arguments or server rejected request
- **THEN** the reason is `iCloud could not use this app’s cloud configuration. An app or service update may be needed.`

#### Scenario: Anything else
- **WHEN** an event fails with an error in no other class
- **THEN** the reason is `iCloud could not complete syncing. Saved data remains available; try again later.`

#### Scenario: Mixed partial errors
- **WHEN** an export fails with partial errors for quota exceeded and network failure
- **THEN** the failure is classed as quota

#### Scenario: Account and configuration partial errors
- **WHEN** an export fails with partial errors for not authenticated and bad container
- **THEN** the failure is classed as account

### Requirement: Most recent failure is shown
Between failed operations, the most recently started failure SHALL be the one shown. The status SHALL show only the class reason, never the raw error.

#### Scenario: Most recent failure is shown
- **WHEN** an upload failed and a later-started download also failed
- **THEN** the status reports the download failure

### Requirement: Combined status text
The combined status text SHALL be the first that applies, in this order: a failure, as `iCloud <setup|download|upload> failed. <reason>` for the most recently started failed operation; work in progress; a completed upload or download; unfinished earlier activity only; otherwise waiting.

#### Scenario: Working
- **WHEN** an export is in progress and nothing has failed
- **THEN** the status reads `iCloud is working. Changes are saved on this device.`

#### Scenario: Recent activity
- **WHEN** an upload completed successfully and nothing is in progress or failed
- **THEN** the status reads `Recent iCloud activity completed.`

#### Scenario: Nothing yet
- **WHEN** no CloudKit activity has been recorded
- **THEN** the status reads `Waiting for iCloud activity. Saved data is available on this device.`

#### Scenario: Unfinished history
- **WHEN** the only recorded event has no end date
- **THEN** the status reads `Previous iCloud activity has no recorded completion. Saved data is available on this device.`

#### Scenario: Offline export
- **WHEN** an upload fails because the device is offline
- **THEN** the status reads `iCloud upload failed. iCloud is unreachable. Check this device’s internet connection; saved data remains available.`

### Requirement: Success never hides a failure or proves delivery
A successful setup, or success on another store or operation, SHALL NOT hide a failure. A failure SHALL be cleared only by a completion on the same store and operation that started later than it; with equal start times the failure SHALL stay. A successful setup SHALL NOT count as an upload or download. No observation SHALL be presented as proof that another device received a change.

#### Scenario: Setup success after an upload failure
- **WHEN** an upload failed and a later setup event succeeds
- **THEN** the status still reports the upload failure

#### Scenario: Only setup succeeded
- **WHEN** the only completed event is a successful setup
- **THEN** the status reads `Waiting for iCloud activity. Saved data is available on this device.`
