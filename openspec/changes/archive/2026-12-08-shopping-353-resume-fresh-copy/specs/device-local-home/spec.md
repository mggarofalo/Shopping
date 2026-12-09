## MODIFIED Requirements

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

