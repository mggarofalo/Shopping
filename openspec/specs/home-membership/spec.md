# home-membership Specification

## Purpose

Covers who belongs to a shared home: member lists and labels, what each role can do, removing members and cancelling invitations, leaving and rejoining, and the native access checks that allow or refuse household writes.

## Requirements

### Requirement: Members come from a fresh read of the share
Home details SHALL list members from a fresh server read of the home's share. An unshared owner home SHALL show a single `You` row. A participant SHALL be a contributor when it has read-write permission and can update the home, and read-only otherwise. Pending participants SHALL be listed under Invitations, not Members.

#### Scenario: Unshared home
- **WHEN** an owner opens details of a home that has never been shared
- **THEN** Members shows one row, `You`

### Requirement: Unsupported shares are refused
The app SHALL accept a share only with no public permission, an accepted current participant, exactly one owner and unique, non-empty participant IDs. Otherwise it SHALL say `This home’s access settings are not supported. Its groceries have been retained.` and keep the home's data.

#### Scenario: Public permission
- **WHEN** a home's share has public read permission
- **THEN** Home details shows the unsupported-settings message and no member actions

### Requirement: Member labels
A member's label SHALL be their email, else their name, else `Owner`, `Contributor` or `Member`; a pending member SHALL read `Invitation pending`. The current user's row SHALL read `<label> · You`, or `You`. The detail line SHALL show the role (`Owner`, `Contributor`, `Read-only access`) unless it repeats the title.

#### Scenario: Named invitation joined
- **WHEN** `Ana Lee` was invited by name and joins with the iCloud name `Ana`
- **THEN** her row shows `Ana` with `Invited as Ana Lee`

### Requirement: Capabilities by access
Owners SHALL invite, rename, remove members, cancel invitations and delete the home. Contributors SHALL rename the home and leave it, but SHALL NOT invite or remove others. Read-only members SHALL NOT rename or invite, and SHALL be able to leave. Member actions SHALL appear only for an owner viewing another, non-owner member.

#### Scenario: Read-only member
- **WHEN** a read-only member opens Home details
- **THEN** there is no rename or invite control, and `Leave Home` is available

### Requirement: Remove a member or cancel an invitation
The owner SHALL be able to `Cancel invitation` for a pending participant or `Remove contributor` for an accepted one, after confirmation; the owner SHALL never be a target. On confirm, the removal SHALL be recorded privately first, then applied to the share only if its members and change tag still match. A cancelled participant SHALL never be shared or resent again.

#### Scenario: Cancel confirmation
- **WHEN** the owner taps `Cancel invitation` for `Ana Lee`
- **THEN** the alert reads `Cancel invitation to “Ana Lee”?` with `This link will no longer let someone join.`, `Cancel Invitation` and `Keep Invitation`

#### Scenario: Remove confirmation
- **WHEN** the owner taps `Remove contributor` for `Sam` in `Garofalo Home`
- **THEN** the alert reads `Remove “Sam”?` with `They’ll lose access to “Garofalo Home”.`, `Remove Member` and `Cancel`

#### Scenario: Cancel pending invitation
- **WHEN** the owner confirms cancelling the pending invitation for `Ana Lee`
- **THEN** the status reads `Cancelling invitation…` until the participant is gone, then `Invitation cancelled`, and sharing it again fails with `This invitation attempt was cancelled. It will not be sent again.`

### Requirement: Unconfirmed removals retry on request
A removal that was attempted but not yet observed SHALL show `Sharing changes pending` with `Retry recorded removals`, and SHALL be retried only when the owner asks. A participant seen again after a completed removal SHALL reopen that removal.

#### Scenario: Removal not yet observed
- **WHEN** a removal was sent but the next read still shows the participant
- **THEN** Home details shows `Sharing changes pending` with `Retry recorded removals`

### Requirement: Home details stay current
Home details SHALL refresh on appear, on pull-to-refresh and when the app becomes active, coalescing concurrent reads so an older read cannot overwrite a newer command's result. Losing ownership, access or the account SHALL withdraw member actions until a matching refresh; connectivity errors SHALL keep the cached actions. One command SHALL run at a time on the screen, and each failure SHALL stay with the command that caused it.

#### Scenario: Offline refresh
- **WHEN** Home details refreshes while offline
- **THEN** the cached members and actions remain and the error reads `iCloud couldn’t be reached. Check your connection and try again.`

#### Scenario: Storage full
- **WHEN** a sharing action fails because iCloud storage is full
- **THEN** the error reads `Your iCloud storage is full. Free up space in iPhone Settings, then try again.`

### Requirement: Leave a home
A non-owner who is an accepted member SHALL be able to tap `Leave Home`, confirmed by `Leave “<home>”?` with `You’ll need another invite to rejoin.` Leaving SHALL record the leave and block the home's effects in one private save, then purge that exact shared zone at most once. The member's personal cart and history SHALL be kept.

#### Scenario: Not an accepted member
- **WHEN** a participant who has not accepted tries to leave
- **THEN** the app refuses with `Only an accepted member can leave this home.`

#### Scenario: Shared zone holds another home
- **WHEN** the shared zone contains another home
- **THEN** the app refuses with `This shared zone contains another home. Leaving it is unavailable.`

### Requirement: Unfinished leaves are only checked
A submitted leave SHALL only be checked afterwards, completing when the shared zone is gone and no local home data remains; it SHALL never be purged again. Unfinished leaves SHALL appear in Homes with their status and `Finish leaving` or a hint.

#### Scenario: Crash during leave
- **WHEN** the app is killed after the leave is submitted
- **THEN** Homes shows `Leaving this home is still being confirmed.` and the app re-checks without purging again

### Requirement: Rejoining needs an explicit grant
After a loss of access or a leave, the app SHALL resume publishing household effects for that home only after an explicit `Open` that records a grant covering the current blocks. A native access refresh SHALL record read-only or writable access but SHALL never create a grant. Effects captured before the leave or loss SHALL NOT be published after rejoining.

#### Scenario: Re-invited member
- **WHEN** a member who left accepts a new invitation and opens the home
- **THEN** new cart activity publishes, and checkouts from before the leave do not

### Requirement: Native access classification
The app SHALL read a shared home's current share to classify access. Unknown item, permission failure or missing zone on a known share, or a non-accepted participant, SHALL record the home as lost; read-only permission SHALL record read-only; read-write SHALL record writable. Network errors SHALL record nothing. Access SHALL be re-read on foreground, on Check status, and after imports that need it. The record SHALL be append-only and private, and a loss SHALL override every other state.

#### Scenario: Network error
- **WHEN** the access read fails because the device is offline
- **THEN** the recorded access is unchanged

### Requirement: Native access controls household writes
Household writes SHALL be refused while access is read-only or lost or the access record forbids publication, and SHALL also respect CloudKit's own permission checks. Owned and local homes SHALL NOT be restricted by this check.

#### Scenario: Owner revokes access
- **WHEN** the owner removes a member and the member's app refreshes access
- **THEN** the member's household edits are refused and their private cart stays usable
