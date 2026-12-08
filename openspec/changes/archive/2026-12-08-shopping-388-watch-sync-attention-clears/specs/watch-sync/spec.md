## MODIFIED Requirements

### Requirement: Sync details
Tapping the button SHALL open `Sync` with the title, the current messages without duplicates, and `Done` (identifiers `watch.sync.details`, `watch.sync.done`). Attention messages SHALL come before the iCloud activity sentence, except that a failure sentence comes first. Sync details SHALL hold at most one history-refresh, invitation or store message; a newer one replaces the older.

#### Scenario: Nothing observed
- **WHEN** no iCloud activity has been observed and nothing needs attention
- **THEN** the details read `Waiting for iCloud activity. Saved data is available on this device.`

#### Scenario: Observed activity
- **WHEN** iCloud is working, or has completed, or a past operation has no recorded completion
- **THEN** the details read `iCloud is working. Changes are saved on this device.`, `Recent iCloud activity completed.` or `Previous iCloud activity has no recorded completion. Saved data is available on this device.`

#### Scenario: Home does not accept changes
- **WHEN** the home is read-only or lost
- **THEN** the details include `Household changes are unavailable. Your personal cart and purchases are saved.`

#### Scenario: Sharing queue
- **WHEN** household changes are waiting to be shared, or sharing them failed
- **THEN** the details include `Some household changes are waiting to be shared.` or `Your changes are saved. Household sharing will retry later.`

#### Scenario: History refresh failed
- **WHEN** imported changes cannot be processed
- **THEN** the details include `Saved data is available. Recent changes could not be refreshed.`

#### Scenario: Failure with other messages
- **WHEN** an upload failed and the account is a saved one
- **THEN** the failure sentence is listed first, followed by the saved account message

#### Scenario: Newer message replaces the older
- **WHEN** a history refresh failed and an invitation is then accepted
- **THEN** the details show only `Invitation accepted. Waiting for your household to arrive.`

#### Scenario: Message stays until the account changes
- **WHEN** an invitation was refused, or the previous account store could not be closed, and later syncs succeed
- **THEN** its message stays and the button keeps reading `Sync needs attention` until the account changes or the app relaunches

## ADDED Requirements

### Requirement: Passing sync messages clear
A history-refresh failure SHALL clear at the next successful history import. `Invitation accepted. Waiting for your household to arrive.` SHALL be information, not attention, and SHALL clear once an import brings changes.

#### Scenario: History failure passes
- **WHEN** a history refresh failed and a later history import succeeds
- **THEN** its message clears, and the button no longer reads `Sync needs attention` for it

#### Scenario: Invitation accepted
- **WHEN** an invitation was accepted and nothing else needs attention
- **THEN** sync details include `Invitation accepted. Waiting for your household to arrive.` and the title is not `Sync needs attention`

#### Scenario: Household arrives after acceptance
- **WHEN** an invitation was accepted and an import then brings changes
- **THEN** the acceptance message clears
