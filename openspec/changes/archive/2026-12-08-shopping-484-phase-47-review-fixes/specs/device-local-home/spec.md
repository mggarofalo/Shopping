## MODIFIED Requirements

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
