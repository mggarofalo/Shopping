# watch-sync Specification

## Purpose

Covers the Watch's own account store and how it stays current: account checks and switches, offline use, rereading, home access, background publication, the sync status button and invitation acceptance. Screens are in `watch-app`; cart commands are in `watch-cart`.

## Requirements

### Requirement: Per-account Watch store
The Watch SHALL keep a separate private and shared store for each iCloud account and SHALL NOT create a home of its own or copy any legacy local data. Every command SHALL recheck the current account before writing.

#### Scenario: First launch
- **WHEN** a signed-in Watch launches for the first time
- **THEN** it creates empty stores for that account and waits for iCloud

### Requirement: Account checks
The Watch SHALL ask iCloud for the account at launch, each time the app becomes active, when the shopper taps `Try again`, and when iCloud reports an account change. At launch it SHALL wait for that answer, or the failure to get one, before opening a store. It SHALL NOT poll. `Try again` SHALL ask once, then reread the store.

#### Scenario: Signed in after launch
- **WHEN** the Watch showed `Set up Shopping` while signed out, and the shopper signs in and returns to the app
- **THEN** the Watch checks the account and opens that account's store

#### Scenario: Try again after an account problem
- **WHEN** `Set up Shopping` shows `Your iCloud account is temporarily unavailable. Try again later.` and iCloud can now answer
- **THEN** tapping `Try again` checks the account and opens that account's store

### Requirement: Saved account works offline
When iCloud cannot answer (no network, a server or authentication error, or a temporarily unavailable account), the Watch SHALL keep using the saved account and every local command SHALL keep working. Sync details SHALL include `Using saved account. Changes sync when iCloud confirms it.`

#### Scenario: Airplane mode
- **WHEN** a synced Watch launches offline
- **THEN** the shopper can add, change, remove, check out and restore

### Requirement: Account change
When the signed-in account changes, signs out or becomes restricted, the Watch SHALL discard unsaved edits, clear the screen to `Loading groceries` and close sheets and notices until the reread finishes, and close the previous account's stores while leaving them on disk. It SHALL NOT show the previous account's cart to another account.

#### Scenario: Queued add after switch
- **WHEN** an add is queued and the account changes before it saves
- **THEN** the add is not written to the new account's cart

#### Scenario: Previous store cannot close
- **WHEN** the previous account's store cannot be closed
- **THEN** the Watch shows `Set up Shopping` with `Saved shopping data could not be opened. Relaunch Shopping to retry; your data is retained.` until relaunched

### Requirement: Home access changes reset the screen
The Watch SHALL treat a home as accepting this shopper's changes unless its saved access record or the last finished iCloud check says it is read-only, lost or deleted. A pending, failed or missing check SHALL NOT block shopping. When this changes, the Watch SHALL discard unsaved edits, close sheets and notices, show `Loading groceries` and reread.

#### Scenario: Verification still pending
- **WHEN** iCloud has not yet confirmed the shopper's access
- **THEN** add, checkout and restore still work

#### Scenario: Access becomes read-only
- **WHEN** a finished check finds the home read-only while the checkout preview is open
- **THEN** the preview closes, groceries empty and the cart remains

### Requirement: Access checks run in the background
The Watch SHALL check home access with iCloud when the store opens, when the app becomes active, after imports that affect access and whenever an account check confirms the same verified account, and then publish saved changes. These checks SHALL NOT delay reads, store switching or commands. A failed check SHALL add `Saved cart available. Home access could not be verified; shared changes are waiting.` to sync details.

#### Scenario: Slow check
- **WHEN** the access check has not returned
- **THEN** the list loads and cart edits save

### Requirement: Rereading
The Watch SHALL reread its store at launch, each time it becomes active, every 60 seconds while active, 200 ms after an import that changed data (requests are merged), after cart saves, and when the shopper taps `Try again` or `Check cart`. During a long run of edits, a waiting reread SHALL run once at least 2 seconds have passed since the last read. iCloud activity alone SHALL update only the sync status.

#### Scenario: iPhone adds a grocery
- **WHEN** the iPhone's new need is imported while the Watch app is open
- **THEN** it appears on the Watch without a tap

### Requirement: Reads never undo or delay edits
Cart edits, checkout, restore and store switching SHALL NOT wait for a read in progress, except that the check after a failed save waits for it. A read that overlaps a local save SHALL be discarded and repeated.

#### Scenario: Import during a save
- **WHEN** an iPhone change imports while a Watch add is saving
- **THEN** the add stays and the imported change appears after the next read

### Requirement: Partial imports degrade only what they describe
While household purchase or demand records are still arriving, the Watch MAY withhold groceries or saved purchases, but SHALL keep the cart, its edits and checkout available, and SHALL add `Some household items are still arriving. Your cart is saved.` to sync details.

#### Scenario: Purchase record half arrived
- **WHEN** a purchase record has arrived without its content
- **THEN** the cart is still listed and editable

### Requirement: Background publication
Saving on the Watch SHALL NOT wait for household publication. Purchases and restores SHALL be queued durably and published later, including after relaunch. The Watch SHALL publish its advisory cart presence on the schedule in cart-presence.

#### Scenario: Checkout offline
- **WHEN** the shopper checks out offline and relaunches
- **THEN** the purchase is still recorded and publishes when the household can receive it

### Requirement: Remote change notifications
The Watch SHALL register for silent remote notifications at launch, without asking for notification permission, so iCloud can deliver changes.

#### Scenario: Launch
- **WHEN** the Watch app launches
- **THEN** no notification permission prompt appears

### Requirement: Sync status button
The groceries, `Stores` and `In cart` screens SHALL offer a sync button (identifier `watch.sync.open`, label `Sync status, <title>`, hint `Show sync details`). The title and icon SHALL be, in priority order: `Sync needs attention` when iCloud reports a failure or any attention message is present; `iCloud working`; `Recent activity completed` after a successful upload or download; otherwise `Waiting for iCloud`. The Watch SHALL NOT show sync banners or rows in the lists.

#### Scenario: Setup finished only
- **WHEN** only iCloud setup has completed
- **THEN** the title is `Waiting for iCloud`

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

### Requirement: Invitation acceptance
When watchOS hands the app a household invitation, the Watch SHALL accept it only with a freshly confirmed account, a matching container, no public permission, a private-user role with read-write or read-only permission, a pending or accepted status, and the account's shared store. The outcome SHALL be reported in sync details and, while no home is shown, on `Set up Shopping`.

#### Scenario: Accepted
- **WHEN** a valid invitation is accepted
- **THEN** sync details say `Invitation accepted. Waiting for your household to arrive.`

#### Scenario: Still leaving the home
- **WHEN** the shopper has not finished leaving the invited home
- **THEN** it is not accepted and sync details say `Finish leaving this home before joining it again. Your personal cart and history are retained.`

#### Scenario: Rejected invitation
- **WHEN** the invitation fails any check other than the membership checks in the next scenario and `Still leaving the home`
- **THEN** it is not accepted and sync details begin `The household invitation could not be accepted.`

#### Scenario: Membership information still arriving
- **WHEN** the join check before acceptance finds that saved membership information has not fully arrived
- **THEN** sync details say only `Saved membership information is still arriving. Check again before joining this home.`, with no prefix

#### Scenario: Outcome before the home arrives
- **WHEN** an invitation is accepted or refused while the Watch shows `Set up Shopping`
- **THEN** `Set up Shopping` shows the same message

#### Scenario: Check fails after acceptance
- **WHEN** CloudKit accepted the share and the join check or account check that follows fails
- **THEN** sync details say `Invitation accepted.` followed by the reason, the button reads `Sync needs attention`, and nothing says the invitation could not be accepted

### Requirement: Passing sync messages clear
A history-refresh failure SHALL clear at the next successful history import. `Invitation accepted. Waiting for your household to arrive.` SHALL be information, not attention, and SHALL clear once an import brings changes. An acceptance reported with a warning SHALL need attention and clear the same way.

#### Scenario: History failure passes
- **WHEN** a history refresh failed and a later history import succeeds
- **THEN** its message clears, and the button no longer reads `Sync needs attention` for it

#### Scenario: Invitation accepted
- **WHEN** an invitation was accepted and nothing else needs attention
- **THEN** sync details include `Invitation accepted. Waiting for your household to arrive.` and the title is not `Sync needs attention`

#### Scenario: Household arrives after acceptance
- **WHEN** an invitation was accepted and an import then brings changes
- **THEN** the acceptance message clears
