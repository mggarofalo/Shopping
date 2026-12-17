# home-lifecycle Specification

## Purpose

Covers homes as a whole in account mode and on the entry screens: the entry screen shown before a home opens, discovery and selection, same-name labels, the Homes control in Settings, the Homes sheet, the read-only home label, and creating, renaming and deleting a home. The device-local home, its Home Settings screen, copying it to iCloud and replacing an untouched starter home are in `device-local-home`. Members, leaving and invitations are in `home-membership` and `home-invitations`.

## Requirements

### Requirement: No home is created automatically
The app SHALL never create a home without the user asking. A fresh install SHALL open the local store. When that store is empty and an iCloud account is available, the app SHALL connect to the account without creating a home. When the account is unavailable, the app SHALL stay on the local store.

#### Scenario: Fresh install with iCloud
- **WHEN** the app is installed on a device signed in to iCloud and launched for the first time
- **THEN** it shows `Loading Homes…` while it connects, and then `Create a Home` with no home created

#### Scenario: Fresh install without iCloud
- **WHEN** the app is launched for the first time with no usable iCloud account
- **THEN** it stays on the local store and shows `Create a Home`

### Requirement: One entry screen before a home opens
Until a home is open, the app SHALL show exactly one entry screen, titled `Shopping`, chosen from the store, account, discovery and invitation state. Every entry screen SHALL show the `Saved personal carts` entry defined in saved-carts. `Check Again` SHALL repeat the foreground refresh.

#### Scenario: Waiting
- **WHEN** the store is opening, discovery is not complete, an invitation is pending, or the first account check is running
- **THEN** the screen shows a progress indicator and `Loading Homes…`, plus `Homes` when a device-local home exists

#### Scenario: Two homes
- **WHEN** an account has two homes and no saved selection
- **THEN** the screen shows `Choose a Home` with `Homes` (identifier `shopping.home.choose`)

#### Scenario: Selected home missing
- **WHEN** the saved home is unavailable, or the store failed to open as a home
- **THEN** the screen shows `Home unavailable` with `Homes` and `Check Again`

#### Scenario: Account unavailable
- **WHEN** the account store is open but no account session exists when the home loads (a launch with no account at all fails earlier, into the account failure screen in persistence-recovery)
- **THEN** the screen shows `Home unavailable` with `Homes` and `Check Again`, and `Sign in to iCloud in iPhone Settings, then check again.`

#### Scenario: Discovery failed
- **WHEN** reading the list of homes fails
- **THEN** the screen shows `Couldn’t load homes` with `Try again.` and `Check Again`, plus `Homes` when a device-local home exists

### Requirement: Empty entry screen
When discovery is complete and finds no homes, the entry screen SHALL offer `Create Home` (identifier `shopping.home.createFirst`). It SHALL always show `Invited? Open your invite link.` Its title SHALL depend on whether this device has ever recorded a home deletion or leave.

#### Scenario: No homes yet
- **WHEN** no home deletion or leave was ever recorded
- **THEN** the screen shows `Create a Home`, `Invited? Open your invite link.` and `Create Home`

#### Scenario: After a deletion or leave
- **WHEN** a home deletion or leave was ever recorded, even long ago
- **THEN** the screen shows `No Homes`, `Invited? Open your invite link.` and `Create Home`

#### Scenario: Homes button on the empty screen
- **WHEN** the empty screen shows and any invitation entry is listed, any home deletion is unfinished, or reading deletion status failed
- **THEN** it also shows `Homes` (identifier `shopping.home.choose`)

#### Scenario: Create the first home fails
- **WHEN** the user taps `Create Home` and creation fails
- **THEN** the screen shows `Couldn’t create home. Try again.` in red

### Requirement: Selection is saved per account and never substituted
The selected home SHALL be saved per account and restored only for the same account binding, container and environment. When the saved home is missing or its access is unresolved, the app SHALL show `Home unavailable` and SHALL NOT open a different home.

#### Scenario: Saved home missing
- **WHEN** the saved home has not finished importing and another home is available
- **THEN** the app shows `Home unavailable` and keeps the saved selection

#### Scenario: Different account
- **WHEN** the user signs in to another iCloud account
- **THEN** the previous account's selection is not used

### Requirement: Automatic opening of a sole home
Without a saved selection, the app SHALL open a home automatically only when discovery is complete, exactly one home exists, its access is resolved, and no invitation is pending. An opened invitation paused with `Not Now` and not yet resolved counts as pending, including after relaunch.

#### Scenario: Sole home opens
- **WHEN** discovery completes with one owned home and nothing is pending
- **THEN** that home opens

#### Scenario: Paused invitation survives relaunch
- **WHEN** the user tapped `Not Now` on an opened invitation with no current home, relaunches, and one home is discovered
- **THEN** the home is not opened automatically

### Requirement: Selection after a home is removed
When a deletion is recorded for the saved home, at any stage, the app SHALL forget only that saved selection, and only if no newer choice or account change happened since the operation was captured. The usual automatic-opening rule SHALL then apply to the remaining homes. A leave SHALL NOT forget the selection: after a leave the saved home is gone, so the app shows `Home unavailable` (see home-membership). The app SHALL never create a replacement home.

#### Scenario: One home remains
- **WHEN** the owner deletes the selected home and one other home remains
- **THEN** the other home opens

#### Scenario: Several homes remain
- **WHEN** the owner deletes the selected home and two other homes remain
- **THEN** the app shows `Choose a Home`

#### Scenario: After leaving the selected home
- **WHEN** a member leaves the selected home and one other home remains
- **THEN** the app shows `Home unavailable` and does not open the other home

#### Scenario: Newer choice wins
- **WHEN** the user selects another home while a deletion of the previously selected home is still running
- **THEN** the deletion completes and the newer selection stays

### Requirement: Home discovery
Discovery SHALL list a household only when its UUID is set and unique, it has exactly one grocery list with a set and unique UUID that points back to it, and both are in the same store. Anything else, including duplicate identities or a list with no household, SHALL mark discovery incomplete and SHALL never be resolved by picking one. The Homes list SHALL be ordered by each home's shown title, localized and case-insensitive, with the object URI as tie-break.

#### Scenario: Incomplete import
- **WHEN** a shared household has arrived but its list has not
- **THEN** the household is not listed and discovery is incomplete

#### Scenario: Deleted home stays hidden
- **WHEN** a deleted home's records are still present in the store
- **THEN** discovery does not list it

#### Scenario: Homes in title order
- **WHEN** this account has `cabin`, `Beach` and `apartment`
- **THEN** Homes lists `apartment`, `Beach`, `cabin` on every device

### Requirement: Deleted homes are hidden
Homes with a recorded deletion in this account, at any stage, SHALL be hidden; an unfinished starter-replacement deletion SHALL NOT hide the starter.

#### Scenario: Deleted homes are hidden
- **WHEN** a deletion of `Beach House` is recorded but not yet submitted
- **THEN** discovery does not list `Beach House`

### Requirement: Home access levels
Discovery SHALL give each home one access level: `Owner` for local and owner-private homes, `Member` for shared homes the user can update, `Read-only` for shared homes the user cannot update, and `Checking access` while access is unresolved.

#### Scenario: Read-only member
- **WHEN** a shared home's records cannot be updated by this account
- **THEN** the home is listed as `Read-only`

#### Scenario: Rejoin pending
- **WHEN** a left home has arrived again but needs an explicit rejoin grant
- **THEN** the home is listed as `Checking access` and cannot be selected

### Requirement: How access levels are decided
A home SHALL be `Checking access`, and not selectable, when it needs a rejoin grant, iCloud reports its access lost, or it is a participant home with no CloudKit container or an unknown role. It SHALL be `Read-only` when its recorded access does not permit publishing or iCloud reports it read-only.

#### Scenario: How access levels are decided
- **WHEN** iCloud reports that the user's access to a shared home is lost
- **THEN** the home is listed as `Checking access` and cannot be selected

### Requirement: Distinct labels for homes with the same name
Homes whose names match, ignoring outer whitespace, the length of inner whitespace runs, case and diacritics, SHALL show a context after the name without changing the saved name. The context SHALL be the role when that role is unique in the group, otherwise a generated tag seeded by the household and list UUIDs. A home whose access is unresolved has no role text, so it SHALL always get a tag. Tags SHALL grow by one word until every title is unique, including against other homes' literal names.

#### Scenario: Owned and joined Home
- **WHEN** the user owns a home named `Home` and has joined another named `Home`
- **THEN** they appear as `Home · Owner` and `Home · Member`

#### Scenario: Two joined homes with the same name
- **WHEN** the user has joined two homes both named `Home`
- **THEN** each shows a two-word tag from a fixed 32-word list, such as `Home · Amber Pine`, and the tag is the same on every device

#### Scenario: Device-local home with the same name
- **WHEN** the device-local home and an owned iCloud home are both named `My Home`
- **THEN** they appear as `My Home · On This iPhone` and `My Home · Owner`

#### Scenario: Names differing only in inner spaces
- **WHEN** the user owns `My Home` and has joined `My  Home` (two spaces)
- **THEN** they appear as `My Home · Owner` and `My  Home · Member`

### Requirement: Homes control in Settings
Settings SHALL show a `Homes` button (identifier `shopping.home.scope`) with the open home's title beneath it, or `Choose a Home` when no home is open. Tapping it SHALL open the Homes sheet.

#### Scenario: Open Homes from Settings
- **WHEN** the user taps `Homes` in Settings
- **THEN** the `Homes` sheet opens

#### Scenario: Accessibility value
- **WHEN** the device-local home `My Home` is open
- **THEN** the button's accessibility value reads `My Home, On This iPhone, Selected`

### Requirement: Homes sheet contents
The `Homes` sheet SHALL list `Your homes` (each discovered home, then the device-local home), pending `Invitations`, `Create Home` when allowed, and status sections for unavailable homes, unfinished leaves, unfinished deletions and starter replacement. It SHALL refresh discovery when it appears in account mode, and `Done` SHALL close it.

#### Scenario: Home rows
- **WHEN** the sheet lists an account home
- **THEN** its row shows the name, a context caption when needed, a checkmark if selected, and a separate details link (identifier `shopping.home.details.<householdID>`)

#### Scenario: Row accessibility
- **WHEN** VoiceOver reads a home row
- **THEN** it reads `Select <title>` with the access level and `Selected` or `Not selected`, and the row has identifier `shopping.home.choice.<storeIdentifier>.<rootURI>`; its details link reads `Details for <title>`

#### Scenario: Device-local row accessibility
- **WHEN** VoiceOver reads the device-local home's row
- **THEN** it reads `Select <title>` with the value `On This iPhone`, or `On This iPhone, Selected` when it is open, and its details link reads `Details for <name>, On This iPhone`

#### Scenario: Unresolved access
- **WHEN** a home's access is `Checking access`
- **THEN** its row is disabled

#### Scenario: Unavailable section
- **WHEN** discovery failed or the saved home is unavailable
- **THEN** the sheet shows `Check Again` with the footer `Home unavailable`

#### Scenario: Invitations
- **WHEN** an invitation is pending and not dismissed
- **THEN** the sheet lists it under `Invitations` by its name, or `Open Invitation` when it has none, with identifier `shopping.home.openInvitation.<id>`

### Requirement: Select a home from the Homes sheet
Selecting a home row SHALL open that home and close the sheet. A failure SHALL leave the selection unchanged and show the app's written reason, or `Couldn’t open home. Try again.` when it has none. The sheet SHALL close itself when the open home it was shown over changes, or when no homes remain.

#### Scenario: Switch home
- **WHEN** the user selects another home in the Homes sheet
- **THEN** the sheet closes, the other home's groceries appear, and commands captured in the old home are refused

#### Scenario: Home held by an invitation
- **WHEN** the user selects a home whose invitation is still pending
- **THEN** it does not open, and the sheet shows `Finish loading and choosing this home in Home invitations before opening it.`

#### Scenario: Sheet errors
- **WHEN** opening an invitation or refreshing homes from the sheet fails
- **THEN** the sheet shows `Couldn’t open invitation. Try again.` or `Couldn’t check homes. Try again.`

### Requirement: Read-only home context
Groceries, Catalog, In cart and My cart SHALL show a read-only home label (identifier `shopping.home.context`, accessibility label `Home`) only when the device-local home is open on an account-connected device, or when more than one home exists counting the device-local home. Switching homes SHALL happen only from Settings.

#### Scenario: Single home
- **WHEN** the account has exactly one home and no device-local home
- **THEN** Groceries shows no home label

#### Scenario: Two homes
- **WHEN** the account has two homes
- **THEN** Groceries shows the open home's title with a house icon as a read-only label

#### Scenario: Device-local home open
- **WHEN** the device-local home is open after the device connected to an account
- **THEN** Groceries shows its name with a phone icon

### Requirement: Create a home
On the empty screen (identifier `shopping.home.createFirst`), and in the Homes sheet while the root is the empty screen (identifier `shopping.home.create`), `Create Home` SHALL create a home named `My Home` in one tap: in account mode in the owner-private store, otherwise in the local store. It SHALL be refused while an invitation is pending or about to open. A created home SHALL open when nothing newer was chosen meanwhile. Failures SHALL read `Couldn’t create home. Try again.`

#### Scenario: One-tap first home
- **WHEN** a new account taps `Create Home` on `Create a Home`
- **THEN** `My Home` is created and opened

### Requirement: Name a new account home
On every other root (waiting, choosing, unavailable or a home open), except on the local store, `Create Home` (identifier `shopping.home.create`) in the Homes sheet SHALL open a `New Home` sheet with a `Name` field (identifier `shopping.home.name`), `Cancel` and `Create`. `Create` SHALL be disabled while the trimmed name is empty or creation is running. On the local store with a home open, the Homes sheet SHALL NOT offer `Create Home`.

#### Scenario: Named home
- **WHEN** the user enters `Beach House` in `New Home` and taps `Create`
- **THEN** a home named `Beach House` is created, the sheet closes and the new home opens

#### Scenario: Blank name
- **WHEN** the `Name` field holds only spaces
- **THEN** `Create` is disabled

#### Scenario: Creation request already finished
- **WHEN** `Create` finds that the pending creation request it would finish has already finished or changed
- **THEN** the sheet stays open and shows `This creation request has already finished or changed. Check Your homes before creating another.`

#### Scenario: Other creation failure
- **WHEN** creating the home fails for a reason the app has no written explanation for
- **THEN** the sheet stays open and shows `Couldn’t create home. Try again.`

### Requirement: Home creation is journalled
Creation SHALL be journalled with its name and household and list UUIDs before saving. A creation SHALL be acknowledged when its result reaches the screen that started it, or when its home is deleted. A journalled creation SHALL never recreate a home that has a deletion record.

#### Scenario: Interrupted first local home
- **WHEN** the app is killed during local first-home creation and relaunched
- **THEN** `My Home` exists once, with the journalled IDs

#### Scenario: Pending account creation is resumed
- **WHEN** an account home named `My Home` was saved but not acknowledged, and the user then creates a home named `Cabin`
- **THEN** the pending `My Home` creation finishes with its original IDs and is acknowledged, and a new home named `Cabin` is created and opens

#### Scenario: Deleted home is not recreated
- **WHEN** a home whose creation is still journalled is deleted
- **THEN** the creation request is retired and a later `Create Home` makes new IDs

### Requirement: Rename a home
Owners and members with write access SHALL be able to rename an account home from its details; read-only members SHALL NOT. Rename SHALL apply to the exact home, even when it is not selected, and SHALL NOT change the selection. A failure SHALL keep the sheet and its draft open and show the error under it.

#### Scenario: Rename controls
- **WHEN** the owner taps the toolbar button `Rename home` (identifier `shopping.home.rename`, accessibility label `Rename <name>`)
- **THEN** a `Rename home` sheet opens with a `Home name` field (identifier `shopping.home.nameEditor`), `Cancel` and a checkmark labelled `Save home name`, disabled while the trimmed name is empty

#### Scenario: Rename inactive home
- **WHEN** the user renames an unselected home from its details
- **THEN** that home's name changes and the selected home stays open

#### Scenario: Contributor rename
- **WHEN** a member with write access renames a joined home and relaunches
- **THEN** the new name is kept

#### Scenario: Read-only member
- **WHEN** a read-only member opens a joined home's details
- **THEN** no `Rename home` button is shown

#### Scenario: Not writable
- **WHEN** the home becomes read-only while the rename sheet is open
- **THEN** the sheet says `This home is not currently writable. Your draft is retained.` and saving is disabled

### Requirement: Delete a home
Only the owner SHALL see `Delete Home` (identifier `shopping.home.delete`) in an account home's details. It SHALL be disabled while another command runs or a deletion of that home is recorded. Deletion SHALL remove only the home graph captured when `Delete Home` was tapped, SHALL keep the owner's private cart and purchase history, and SHALL proceed through recorded stages: retained, submitted, completed.

#### Scenario: Owner confirmation
- **WHEN** the owner taps `Delete Home` on `Garofalo Home`
- **THEN** the alert reads `Delete “Garofalo Home”?` with `Deletes its list, catalog, and settings for everyone. This can’t be undone.`, `Delete Home` (identifier `shopping.home.confirmDelete`) and `Cancel` (identifier `shopping.home.cancelDelete`)

#### Scenario: Member tries to delete
- **WHEN** a member opens a joined home's details
- **THEN** no `Delete Home` button is shown

#### Scenario: Deletion completes
- **WHEN** the owner confirms deletion and it completes while other homes remain
- **THEN** the details close and the home disappears from Homes

### Requirement: Recorded deletions hide the home
A deletion SHALL hide the home as soon as it is recorded, at any stage; until it completes, the home is reachable only through the `Home deletion` section in Homes. The details' own deletion status is held in memory only, so it shows only while the same details stay open.

#### Scenario: Recorded deletions hide the home
- **WHEN** a deletion was recorded and the details are closed and reopened
- **THEN** the home is gone from Homes and its deletion appears only in the `Home deletion` section

### Requirement: Deletion errors
Deletion failures SHALL appear in the deletion section (identifier `shopping.home.error`). When a confirmation fails and a deletion may have been recorded, the details SHALL show the failure with the recorded stage, or `Deletion needs attention.` when the check cannot tell, and `Check Deletion`, which retries the same command; `Delete Home` SHALL stay disabled meanwhile. A check that proves nothing was recorded SHALL clear the stage and `Check Deletion` and re-enable `Delete Home`.

#### Scenario: Error messages
- **WHEN** deletion is refused
- **THEN** the message includes `Only the owner can delete this home.`, `This home changed. Reopen Home Settings.`, `Sharing is still finishing. Try again shortly.`, `Deleting this home is still being confirmed.` or `This home couldn’t be deleted.`; iCloud and storage failures use the sharing error messages in home-membership, such as `iCloud is busy. Try again in a moment.`

#### Scenario: Home changed after confirmation was prepared
- **WHEN** an item is added to the home between tapping `Delete Home` and confirming
- **THEN** nothing is deleted or recorded, the details show `This home changed. Reopen Home Settings.` without `Deletion needs attention.` or `Check Deletion`, and `Delete Home` stays enabled

#### Scenario: Check proves nothing was recorded
- **WHEN** a refused confirmation could not be checked, the details show `Deletion needs attention.`, and `Check Deletion` then finds no recorded deletion
- **THEN** the details show `This home wasn’t deleted.` without `Deletion needs attention.` or `Check Deletion`, and `Delete Home` is enabled

### Requirement: Shared and unshared deletion safety
A shared home SHALL be deleted by purging its share zone, after confirming the user still owns the share and every object in the zone belongs to the home. An unshared owned home SHALL first prove that no share exists: a recorded share must be reported absent by the server, and an unresolved share attempt SHALL block deletion.

#### Scenario: Unresolved share
- **WHEN** an owner deletes a home whose share attempt is unresolved
- **THEN** deletion fails with `Sharing is still finishing. Try again shortly.`

#### Scenario: Share reappears
- **WHEN** a recorded share is found again after the confirmation was prepared
- **THEN** deletion is refused with `Sharing is still finishing. Try again shortly.`

### Requirement: Checking an unfinished deletion
Checking a recorded deletion SHALL reuse the recorded command.

#### Scenario: Uncertain outcome
- **WHEN** the network drops while a shared home is being deleted
- **THEN** Home details show `Deleting home…` (identifier `shopping.home.deletionStatus`) and `Check Deletion` (identifier `shopping.home.checkDeletion`), and checking completes the same recorded deletion

#### Scenario: Retained deletion
- **WHEN** a deletion was recorded but not yet submitted, in the same details session
- **THEN** Home details show `Deletion needs attention.` with `Check Deletion`

#### Scenario: Resumed on foreground
- **WHEN** a shared deletion was recorded but not submitted, and the app returns to the foreground
- **THEN** the deletion is submitted and the zone purged without the user tapping anything

### Requirement: Unfinished deletions resume automatically
On every store open, foreground refresh and Homes `Check Again`, the app SHALL also resume, without a new confirmation, each unfinished non-starter deletion recorded in the open primary store, and the device-local home's; a retained shared deletion is then submitted and its zone purged.

#### Scenario: Unfinished deletions resume automatically
- **WHEN** a deletion recorded for another account is in the store
- **THEN** it is not resumed

### Requirement: Automatic resume limits
This SHALL be skipped while a deletion is running. A failure SHALL show `Couldn’t check deletion. Try again.` in the `Home deletion` section. For a submitted shared deletion, when the zone is gone the check SHALL clean up local leftovers and complete; when the zone still exists it SHALL revalidate ownership and purge that same zone again. A deletion recorded for another account SHALL NOT be retried.

#### Scenario: Automatic resume limits
- **WHEN** a deletion is already running when the app returns to the foreground
- **THEN** no other deletion is resumed, and a failed resume shows `Couldn’t check deletion. Try again.`

### Requirement: Unfinished deletions in Homes
The Homes sheet SHALL show a `Home deletion` section for every recorded deletion that is not completed, even after the home itself has gone, with per-entry identifiers `shopping.home.deletionStatus.<id>` and `shopping.home.checkDeletion.<id>`. When nothing is unfinished but reading deletion status failed, the section SHALL show `Check Again` (identifier `shopping.home.checkDeletionStatus`).

#### Scenario: Check from Homes
- **WHEN** a submitted deletion of `Garofalo Home` is listed and the user taps `Check Again`
- **THEN** the entry shows `Garofalo Home` and `Deleting home…`, `Checking deletion…` shows while the check runs, and the entry disappears once completed

#### Scenario: Check fails
- **WHEN** checking from Homes fails
- **THEN** the section shows `Couldn’t check deletion. Try again.`

### Requirement: Home details use the distinct label
When a home's name needs a context in the Homes list, its Home details SHALL use the same label, `<name> · <context>`, for the navigation title and for the `Leave` and `Delete` confirmation titles. The saved name and the rename field SHALL keep the plain name.

#### Scenario: Deleting one of two same-named homes
- **WHEN** the user owns `Home` and has joined another `Home`, and opens the owned one's details and taps `Delete Home`
- **THEN** the details are titled `Home · Owner` and the confirmation reads `Delete “Home · Owner”?`
