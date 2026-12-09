## MODIFIED Requirements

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
