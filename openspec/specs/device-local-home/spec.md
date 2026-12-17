# device-local-home Specification

## Purpose

Covers the home saved only on this iPhone: keeping it when the device joins or connects to an account, opening it from Homes, its `Home Settings` screen (rename, delete), copying it to iCloud, and replacing an untouched starter home when an invitation opens. Account homes, discovery and the Homes sheet are in `home-lifecycle`.

## Requirements

### Requirement: The device-local home is kept separately
A device that connects to an account, or joins a shared home, while it has a local home SHALL keep that local home as a separate home labelled `On This iPhone`, without copying it or attributing its carts to the shopper. The local home and any iCloud copy of it SHALL never be open at the same time.

#### Scenario: Join keeps local home
- **WHEN** a user with a local `My Home` accepts an invitation
- **THEN** the joined home opens and `My Home` remains in Homes as `On This iPhone`

#### Scenario: Account change
- **WHEN** the device-local home was kept for one account and the user signs in to another
- **THEN** the device-local home stays reachable and is not copied into the new account

### Requirement: Open the device-local home
Selecting the `On This iPhone` row (identifier `shopping.home.retainedLocal`) SHALL first check that the saved record still names the same store and home, then open the local store offline in place of the account stores. The choice SHALL survive relaunch. While it is open, account discovery SHALL be suspended.

#### Scenario: Open and relaunch
- **WHEN** the user opens the `On This iPhone` home and relaunches the app
- **THEN** the same local home opens again, offline

#### Scenario: Already open
- **WHEN** the device-local home is open and the user selects its row again
- **THEN** the sheet closes and nothing else changes

#### Scenario: Open fails
- **WHEN** the saved record no longer matches the local store
- **THEN** the Homes sheet shows `Couldn’t open home. Try again.`

### Requirement: Local home details when closed
When the device-local home is not the open home, its details link (identifier `shopping.home.details.local`) SHALL show a read-only summary instead of `Home Settings`.

#### Scenario: Details for a closed local home
- **WHEN** the user taps the details link of a closed `My Home`
- **THEN** a screen titled `My Home` shows `Name`, `Storage` `On This iPhone` and `Select this Home to manage its local settings.`

### Requirement: Home Settings for the local home
When the local home is open, its details link SHALL open `Home Settings`. Only one command SHALL run at a time across copying, renaming and deleting, and each failure SHALL stay with the command that produced it. The screen SHALL close when the app switches to an account store.

#### Scenario: Contents
- **WHEN** `Home Settings` opens on the local store
- **THEN** it shows `Name` (identifier `shopping.home.rename`), `Storage` `On This iPhone`, the iCloud button and `Delete Home` (identifier `shopping.home.delete`)

#### Scenario: One command at a time
- **WHEN** a copy to iCloud is running
- **THEN** `Name`, `Delete Home` and the iCloud button are disabled

### Requirement: Rename the local home
Tapping `Name` SHALL open the `Rename home` sheet, which keeps a home-name draft under `editor-drafts`. Renaming SHALL apply only to the exact local home `Home Settings` was opened for, and SHALL be refused once that screen's presentation has been replaced.

#### Scenario: Rename
- **WHEN** the user enters `Cabin` in `Home name` (identifier `shopping.home.nameEditor`) and taps `Save home name`
- **THEN** the local home is named `Cabin` and the sheet closes

#### Scenario: Stale screen
- **WHEN** the app switched stores after `Home Settings` opened
- **THEN** the sheet says `This home is not currently writable. Your draft is retained.` and saving is disabled

#### Scenario: Rename fails
- **WHEN** saving the name fails
- **THEN** the sheet shows `Couldn’t rename home. Try again.`

### Requirement: Delete the local home
`Delete Home` SHALL be offered only on the local store with a home open, not while account stores are open. Deletion SHALL be recorded before saving, SHALL remove only the captured home, and SHALL finish after relaunch if interrupted. After it completes, the app SHALL show the empty entry screen.

#### Scenario: Confirmation
- **WHEN** the user taps `Delete Home` on `My Home`
- **THEN** the alert reads `Delete “My Home”?` with `Deletes its list, catalog, and settings. This can’t be undone.`, `Delete Home` (identifier `shopping.home.confirmDelete`) and `Cancel` (identifier `shopping.home.cancelDelete`)

#### Scenario: Delete the only local home
- **WHEN** the user confirms deletion of the local `My Home`
- **THEN** the home is removed, stays removed after relaunch, and the app shows `No Homes` with `Create Home`

### Requirement: Unfinished local deletion
A confirmed local deletion that has not completed SHALL be shown in `Home Settings`, including after leaving and returning to the screen, with a check instead of another deletion. A check that proves nothing was recorded SHALL remove the deletion status and `Check Deletion` and make `Delete Home` available again.

#### Scenario: Uncertain confirmation
- **WHEN** confirming a local deletion throws
- **THEN** the screen shows `Couldn’t confirm deletion. Check status.` (identifier `shopping.home.deletionError`) together with the stage text, `Deletion needs attention.` or `Deleting home…` (identifier `shopping.home.deletionStatus`), and `Check Deletion` (identifier `shopping.home.checkDeletion`); if the check finds the deletion completed, only the error shows

#### Scenario: Other errors
- **WHEN** preparing or checking a local deletion fails
- **THEN** the screen shows `Couldn’t prepare deletion. Try again.` or `Couldn’t check deletion. Try again.` (identifier `shopping.home.deletionError`)

#### Scenario: Refused before anything was recorded
- **WHEN** confirming a local deletion is refused before the deletion is recorded, for example because the home changed
- **THEN** the screen shows the reason, such as `This home changed. Reopen Home Settings.` (identifier `shopping.home.deletionError`), without a deletion status or `Check Deletion`, and `Delete Home` stays enabled

#### Scenario: Check proves nothing was recorded
- **WHEN** the screen shows `Deletion needs attention.` and `Check Deletion` finds no recorded deletion
- **THEN** the screen shows `This home wasn’t deleted.` (identifier `shopping.home.deletionError`) without a deletion status or `Check Deletion`, and `Delete Home` is enabled

### Requirement: Copy the local home to iCloud
`Home Settings` SHALL offer `Use iCloud` (identifier `shopping.home.useICloud`) with the footer `Copies this home to iCloud without In cart status. Your local home stays saved.` Tapping it SHALL capture and journal a copy, switch the app to account mode and keep the local home as the `On This iPhone` home. `Use iCloud` SHALL need a verified, not cached, iCloud account. The copy SHALL be applied once, into a new owned iCloud home with new UUIDs, when the account store opens.

#### Scenario: Copy keeps source
- **WHEN** the user taps `Use iCloud` on `My Home`
- **THEN** a new owned iCloud home named `My Home` opens, and the `On This iPhone` home, its cart flags and its clear history are unchanged

#### Scenario: What is copied
- **WHEN** the local home has stores, categories, people, archived and active catalog items, and active and archived groceries
- **THEN** the copy has the name, stores, categories, people and all catalog items, and only the unarchived groceries

#### Scenario: Progress
- **WHEN** the copy is running, or `Use iCloud` is switching the app to the account
- **THEN** `Home Settings` shows `Copying home…` (identifier `shopping.home.copyingToICloud`)

#### Scenario: Opening iCloud Homes
- **WHEN** `Open iCloud Homes` is switching the app to the account, which copies nothing
- **THEN** the same row reads `Opening iCloud Homes…`

#### Scenario: Copy refused
- **WHEN** the local home cannot be captured because it changed or its records are inconsistent
- **THEN** nothing is copied and `Home Settings` shows the written reason, such as `Home setup has changed. Check your homes before continuing.` or `This device’s home changed. Open it and try again.`

#### Scenario: Footer warns about cart status
- **WHEN** the user opens `Home Settings` for a device-only home that has not been copied
- **THEN** the footer under `Use iCloud` reads `Copies this home to iCloud without In cart status. Your local home stays saved.`

### Requirement: What the copy contains
Copied groceries SHALL be in no cart and have no clear history, and each SHALL start as a new active grocery at revision 0. A copied grocery whose stored kind is blank or unknown SHALL be saved as remembered when it names a catalog item and as one-time otherwise.

#### Scenario: What the copy contains
- **WHEN** the local home has a carted grocery and a clear operation and the user taps `Use iCloud`
- **THEN** the copied grocery is in no cart and the iCloud home has no clear history

#### Scenario: Grocery from old data with no kind
- **WHEN** the local home has an `Apples` grocery for the catalog item `Apples` and a `Bread` grocery with no catalog item, both stored with a blank kind, and the user taps `Use iCloud`
- **THEN** the copied `Apples` is remembered, the copied `Bread` is one-time, and both are at revision 0

### Requirement: Copy failure after the switch
If the copy fails after the switch to account mode, it SHALL stay journalled and SHALL resume only when `Use iCloud` is tapped again on the local home. The app SHALL show `The copy to iCloud didn’t finish: <reason> Tap Use iCloud on this home to try again.` in Homes under the `On This iPhone` row (identifier `shopping.home.copyError`) and in the local Home Settings, across store switches, until a copy finishes, `Use iCloud` is tapped again, or that home stops being the kept home.

#### Scenario: Copy failure after the switch
- **WHEN** the copy fails after the app switched to account mode
- **THEN** the copy stays journalled, Homes explains that the copy didn’t finish, and `Use iCloud` on the local home resumes it

#### Scenario: Message survives switching back
- **WHEN** the copy failed after the switch and the user opens the local home
- **THEN** its Home Settings still show that the copy didn’t finish

#### Scenario: Kept home deleted or replaced
- **WHEN** the copy failed, the user deletes that local home, then creates another one and keeps it on this iPhone
- **THEN** no copy failure is shown for the new home

### Requirement: One copy per local home
A second `Use iCloud` for the same local home SHALL reuse the journalled copy instead of starting another. While that copy is not yet bound to an account store, it SHALL take the new capture, so edits made since are copied; once bound, it SHALL finish with its first capture. Only after the copied iCloud home is deleted SHALL one new copy be allowed.

#### Scenario: Pending copy resumes
- **WHEN** a copy was journalled but the app stopped before switching to the account, the user edits the local home, and taps `Use iCloud` again
- **THEN** the same copy resumes with the edited content

#### Scenario: Copy already bound to the account store
- **WHEN** a copy was bound to the account store but not acknowledged, and the user taps `Use iCloud` again after editing
- **THEN** the copy finishes with the content captured the first time and no second home is created

#### Scenario: Already copied
- **WHEN** the device-local home is open and its copy still exists
- **THEN** the button reads `Open iCloud Homes` (identifier `shopping.home.openICloud`) with the footer `Your home stays on this iPhone.`, and tapping it reconnects to the account

#### Scenario: Another account signed in
- **WHEN** the device-local home is open and a different verified iCloud account is signed in from the one it was kept for
- **THEN** the button reads `Open iCloud Homes` with the footer `Your home stays on this iPhone.`, and tapping it reconnects to that account without copying anything

#### Scenario: Copied home deleted
- **WHEN** the owner deletes the iCloud copy and taps `Use iCloud` on the local home again
- **THEN** a second, new iCloud home is created

### Requirement: Copy selection
After a copy, the copied home SHALL be selected only if the user made no newer home choice and the account is unchanged. If discovery has not yet found the copy, the selection SHALL wait for it within the same account.

#### Scenario: Newer choice
- **WHEN** the user picks another home while the copy is running
- **THEN** the copy finishes and the user's choice stays selected

### Requirement: Starter replacement offer
When an invitation accepted while the local home was open is about to open, and that local home is a starter created by this app that has never changed, the invitation sheet SHALL offer to replace it. A starter qualifies only when its store holds nothing but that home and its list, and no change has been saved since creation.

#### Scenario: Offer
- **WHEN** an untouched starter `My Home` exists and the invitation to `Beach House` opens
- **THEN** the sheet is titled `Use Beach House?` and offers `Replace My Home` (identifier `shopping.replacement.replace`) and `Keep Both Homes` (identifier `shopping.replacement.keepBoth`), with the footer `Replacing removes your empty My Home. It does not move groceries or carts.`

#### Scenario: Populated starter
- **WHEN** the local home has one catalog item and an invitation is accepted
- **THEN** no replacement is offered and both homes are kept

#### Scenario: Rename and rename back
- **WHEN** the starter was renamed and then renamed back to its original name
- **THEN** no replacement is offered

### Requirement: Confirm starter replacement
`Replace` SHALL ask for confirmation. Replacement SHALL first open the invited home, then delete only that starter. `Keep Both Homes` SHALL open the invitation and never delete anything.

#### Scenario: Confirmation text
- **WHEN** the user taps `Replace My Home` for the invited `Beach House`
- **THEN** the alert reads `Replace “My Home” with “Beach House”?` with `Removes your empty My Home after Beach House is ready. This cannot be undone.`, `Cancel` and `Replace Home`

#### Scenario: Same names
- **WHEN** the starter and the invited home are both named `Home`
- **THEN** the alert reads `Replace “Home (On This iPhone)” with “Home (Invited Home)”?`

#### Scenario: Replace
- **WHEN** the user confirms `Replace Home`
- **THEN** the invited home opens and the local starter is removed

#### Scenario: Progress
- **WHEN** a confirmed replacement is running
- **THEN** the sheet shows a progress row (identifier `shopping.replacement.progress`) reading `Opening <invited home>…`, then `Removing <starter name>…` while the starter is removed, then `Replacement complete`

#### Scenario: Replacement fails
- **WHEN** the replacement throws
- **THEN** the sheet shows `Couldn’t finish replacement. Review its status in Homes.`

### Requirement: Starter replacement never deletes on its own
If the user's home choice or account changes before deletion is prepared, the starter SHALL be kept. Relaunch SHALL never start a deletion. An interrupted or failed replacement SHALL be reviewable in Homes under `Starter Home replacement`. A starter kept without the user choosing Keep SHALL say why there: `<name> was kept because it changed.` or `<name> was kept because your Home choice changed.`

#### Scenario: Interrupted replacement
- **WHEN** the app is killed after the invited home opens but before the starter is deleted
- **THEN** after relaunch the starter still exists, and Homes shows `Starter Home replacement needs attention.`, `Your joined Home remains available. Review the original Home before continuing removal.`, `Review Again` and `Keep My Home`

#### Scenario: Review again
- **WHEN** the user taps `Review Again`
- **THEN** an alert asks `Remove empty “My Home”?` with `Rechecks this starter and the joined Home before continuing removal. Completed removal cannot be undone.`, `Cancel` and `Remove Starter Home`

#### Scenario: Keep after interruption
- **WHEN** the user taps `Keep My Home`
- **THEN** the starter stays and the status reads `My Home was kept.`

#### Scenario: Review or keep fails
- **WHEN** reviewing or keeping fails
- **THEN** the section shows `Couldn’t finish. Keep your Homes and check again.`

#### Scenario: Starter changed during the join
- **WHEN** `My Home` gains an item after the user chose to replace it and before it is removed
- **THEN** the starter stays and Homes reads `My Home was kept because it changed.`

#### Scenario: Home choice changed during the join
- **WHEN** the user opens another home before the starter's removal is prepared
- **THEN** the starter stays and Homes reads `My Home was kept because your Home choice changed.`

### Requirement: Replacement notice
While no replacement, retry or keep is running, the root screen SHALL show a top bar (identifier `shopping.replacement.notice`) that opens Homes when an unfinished replacement is recorded for the current account, including one found at launch, or when a replacement, retry or recovery check has failed in this run of the app. A finished replacement with no failure in this run SHALL appear only in Homes.

#### Scenario: Notice text
- **WHEN** a replacement of `My Home` failed and the starter was kept
- **THEN** the bar reads `My Home was kept.` with `Homes`; for any other unfinished stage it reads `Replacement needs attention.`

#### Scenario: Interrupted replacement found at launch
- **WHEN** the app relaunches after a starter Home replacement was interrupted
- **THEN** the bar reads `Replacement needs attention.` with `Homes`, and tapping it opens Homes with `Starter Home replacement`

#### Scenario: Completed replacement
- **WHEN** a replacement completed
- **THEN** Homes reads `My Home was replaced.`
