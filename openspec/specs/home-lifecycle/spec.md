# home-lifecycle Specification

## Purpose

Covers homes as a whole: entry screens before a home opens, discovery and selection, same-name labels, the Homes sheet, creating, renaming and deleting homes, the device-local home, copying it to iCloud and replacing an untouched starter home.

## Requirements

### Requirement: No home is created automatically
The app SHALL never create a home on its own. On a fresh launch in local mode with an empty local store and an available iCloud account, the app SHALL switch to account mode without creating a home. With iCloud unavailable, the app SHALL stay in local mode and let the user create a local home explicitly.

#### Scenario: Fresh install with iCloud
- **WHEN** the app is installed on a device signed in to iCloud and launched
- **THEN** it opens in account mode and shows `Create a Home`, with no home created

### Requirement: Entry screens before a home opens
Before groceries appear, the app SHALL show one entry screen titled `Shopping`, chosen from the store, account, discovery and invitation state. Each entry screen SHALL offer `Saved personal carts` whenever a personal cart service exists.

#### Scenario: No homes yet
- **WHEN** the account has no homes and the user has never deleted or left one
- **THEN** the screen shows `Create a Home`, `Invited? Open your invite link.` and `Create Home`

#### Scenario: After a deletion
- **WHEN** the account has no homes and the user once deleted or left a home
- **THEN** the screen shows `No Homes` with `Create Home` and no invite hint

#### Scenario: Two homes
- **WHEN** an account has two homes and no saved selection
- **THEN** the screen shows `Choose a Home` with `Homes`

#### Scenario: Selected home missing
- **WHEN** the saved home is missing, the account is unavailable, or setup failed
- **THEN** the screen shows `Home unavailable` with `Homes` and `Check Again`

#### Scenario: Discovery failed
- **WHEN** reading the list of homes fails
- **THEN** the screen shows `Couldn’t load homes` with `Try again.` and `Check Again`

### Requirement: Selection is saved per account and never substituted
The selected home SHALL be saved per account and restored only for the same account, container and environment. When the saved home is not available, the app SHALL show `Home unavailable` and SHALL NOT open a different home. Without a saved selection, the app SHALL open a home automatically only when discovery is complete, exactly one home exists with resolved access, no invitation is pending, and the user has not chosen `Not now`.

#### Scenario: Saved home missing
- **WHEN** the saved home has not finished importing and another home is available
- **THEN** the app shows `Home unavailable` and keeps the saved selection

#### Scenario: Not now survives relaunch
- **WHEN** the user chose `Not now` with no current home, relaunches, and one home is discovered
- **THEN** the home is not opened automatically

#### Scenario: Different account
- **WHEN** the user signs in to another iCloud account
- **THEN** the previous account's selection is not used

### Requirement: Home discovery
Discovery SHALL list a household only when its UUID is set and unique, it has exactly one grocery list that points back to it, and both are in the same store; anything else SHALL mark discovery incomplete. Access SHALL be `Owner` for local and owner-private homes, `Member` for shared homes the user can edit, `Read-only` otherwise, and `Checking access` while unresolved. Homes deleted in this account SHALL be hidden permanently. Homes SHALL be listed in a stable order by stored object URI.

#### Scenario: Incomplete import
- **WHEN** a shared household has arrived but its list has not
- **THEN** the household is not listed and discovery is incomplete

### Requirement: Distinct labels for homes with the same name
Homes whose names match ignoring case, diacritics and spacing SHALL show a context after the name without changing the saved name: `On This iPhone`, `Owner`, `Member` or `Read-only` when that tells them apart, otherwise a two-word tag from a fixed word list seeded by the household and list UUIDs, so it is the same on every device. Tags SHALL grow by one word until every title is unique, including against other homes' literal names.

#### Scenario: Owned and joined Home
- **WHEN** the user owns a home named `Home` and has joined another named `Home`
- **THEN** they appear as `Home · Owner` and `Home · Member`

### Requirement: Homes sheet
Settings SHALL show the current home (or `Choose a Home`) as a button that opens the `Homes` sheet. The sheet SHALL list `Your homes` with a checkmark on the selected one and a separate details link for each, the device-local home with `On This iPhone`, pending `Invitations`, `Create Home` in account mode or when there are no homes, and status sections for unavailable homes, leaving, deletion and starter replacement.

#### Scenario: Switch home
- **WHEN** the user selects another home in the Homes sheet
- **THEN** the sheet closes, the other home's groceries appear, and commands captured in the old home are refused

#### Scenario: Home held by an invitation
- **WHEN** the user selects a home whose invitation is still pending
- **THEN** it does not open, and the sheet says `Finish loading and choosing this home in Home invitations before opening it.`

### Requirement: Read-only home context
Groceries, Catalog and the carts SHALL show a read-only home label only when more than one home exists or the device-local home is open. Switching homes SHALL happen only in Settings.

#### Scenario: Single home
- **WHEN** the account has exactly one home
- **THEN** Groceries shows no home label

### Requirement: Create a home
On the empty entry screen, `Create Home` SHALL create a home named `My Home` in one tap: in account mode in the owner-private store, otherwise in the local store. In account mode with homes, `Create Home` SHALL open a `New Home` sheet with a `Name` field; `Create` SHALL be disabled while the trimmed name is empty. Failures SHALL read `Couldn’t create home. Try again.`

#### Scenario: One-tap first home
- **WHEN** a new account taps `Create Home` on `Create a Home`
- **THEN** `My Home` is created and opened

### Requirement: Home creation is journalled
Creation SHALL be journalled with its name and household and list UUIDs before saving, so an interrupted creation finishes with the same name and IDs on the next launch. A journalled creation SHALL never recreate a home that was deleted.

#### Scenario: Interrupted first home
- **WHEN** the app is killed during local first-home creation and relaunched
- **THEN** `My Home` exists once, with the journalled IDs

### Requirement: Rename a home
Owners and members with write access SHALL be able to rename a home from its details with `Rename home`; read-only members SHALL NOT. The local home SHALL be renamed from `Home Settings`. Rename SHALL apply to the exact home, even when it is not selected, and SHALL NOT change the selection. A blank name SHALL be rejected.

#### Scenario: Rename inactive home
- **WHEN** the user renames an unselected home from its details
- **THEN** that home's name changes and the selected home stays open

#### Scenario: Not writable
- **WHEN** the home becomes read-only while the rename sheet is open
- **THEN** the sheet says `This home is not currently writable. Your draft is retained.`

### Requirement: Delete a home
Only the owner SHALL be able to delete an account home; a local home SHALL be deletable from `Home Settings`. Deletion SHALL remove only the captured home, SHALL keep the owner's private cart and history, and SHALL proceed through recorded stages (retained, submitted, completed) so that it never runs twice. A completed deletion SHALL hide the home permanently and SHALL NOT create a replacement.

#### Scenario: Owner confirmation
- **WHEN** the owner taps `Delete Home` on `Garofalo Home`
- **THEN** the alert reads `Delete “Garofalo Home”?` with `Deletes its list, catalog, and settings for everyone. This can’t be undone.`

#### Scenario: Member tries to delete
- **WHEN** a member opens a joined home's details
- **THEN** no `Delete Home` button is shown

### Requirement: Shared and unshared deletion safety
A shared home SHALL be deleted by purging its share zone, after confirming the user owns the share and every object in the zone belongs to the home. An unshared owned home SHALL first prove no share exists. When the outcome is uncertain, the app SHALL offer `Check Deletion` and SHALL never delete again.

#### Scenario: Unresolved share
- **WHEN** an owner deletes a home whose share attempt is unresolved
- **THEN** deletion fails with `Sharing is still finishing. Try again shortly.`

#### Scenario: Uncertain outcome
- **WHEN** the network drops while a shared home is being deleted
- **THEN** Home details show `Check Deletion` and `Deleting home…`, and checking completes the deletion without deleting again

### Requirement: The device-local home
A device that joins a shared home while it has a local home SHALL keep that local home as a separate `On This iPhone` home, without copying it or attributing carts. Opening it SHALL validate that the same store and home still exist, then mount it offline in place of the account stores. The local home and any iCloud copy of it SHALL never be mounted together.

#### Scenario: Join keeps local home
- **WHEN** a user with a local `My Home` accepts an invitation
- **THEN** the joined home opens and `My Home` remains in Homes as `On This iPhone`

### Requirement: Copy the local home to iCloud
`Home Settings` for the local home SHALL offer `Use iCloud` with `Copies this home to iCloud. Your local home stays saved.` It SHALL copy the home's name, stores, categories, people, catalog items and active groceries into a new owned iCloud home with new UUIDs, leaving the local home, its cart flags and its clear history unchanged. The copy SHALL be journalled and applied exactly once. Once copied, the button SHALL read `Open iCloud Homes`.

#### Scenario: Copy keeps source
- **WHEN** the user taps `Use iCloud` on `My Home`
- **THEN** a new owned iCloud home named `My Home` opens, and the `On This iPhone` home is unchanged

#### Scenario: Local home changed
- **WHEN** the local home changed after the copy was prepared
- **THEN** the copy fails with `This device’s home changed. Open it and try again.`

### Requirement: Copy selection and repeat copies
After a copy, the copied home SHALL be selected only if the user made no newer choice and the account is unchanged. Deleting the copied home SHALL allow one new copy.

#### Scenario: Newer choice
- **WHEN** the user picks another home while the copy is running
- **THEN** the copy finishes and the user's choice stays selected

### Requirement: Replace an untouched starter home
When an accepted invitation is about to open and the device has a local starter home created by this app that has never changed, the invitation SHALL offer `Replace <source>` or `Keep Both Homes`, with `Replacing removes your empty <source>. It does not move groceries or carts.` Replacement SHALL first open the invited home, then delete only that starter. Any change to the starter, including a rename and rename back, SHALL disqualify it.

#### Scenario: Populated starter
- **WHEN** the local home has one catalog item and an invitation is accepted
- **THEN** no replacement is offered and both homes are kept

### Requirement: Starter replacement never deletes on its own
If the user's choice or account changes before deletion is prepared, the starter SHALL be kept. Relaunch SHALL never start a deletion; an interrupted replacement SHALL be reviewable in Homes under `Starter Home replacement`.

#### Scenario: Interrupted replacement
- **WHEN** the app is killed after the invited home opens but before the starter is deleted
- **THEN** after relaunch the starter still exists and Homes offers `Review Again` and `Keep <source>`
