## MODIFIED Requirements

### Requirement: iCloud failure notice
The screen SHALL show at most one `iCloud needs attention` notice, for the most important failure across this account's stores in the order account, quota, permission, configuration, network, service, unknown. It is the same ranking cloud-sync-status uses within one event. Network and service failures SHALL be suppressed while using a cached account, and permission failures while the home is unavailable.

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
