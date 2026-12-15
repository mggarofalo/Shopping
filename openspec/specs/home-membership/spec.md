# home-membership Specification

## Purpose

Covers who belongs to a shared home: the Members list and its labels, what each role can do, removing members and cancelling invitations, leaving and rejoining, and the native access checks that allow or refuse household writes. Behaviour here is proven by local tests and simulated replicas; live sharing between two real iCloud accounts is not yet proven on physical devices.

## Requirements

### Requirement: Members come from a fresh read of the share
Home details SHALL list members under `Members` (`shopping.home.membersHeading`) from a fresh server read of the home's share. A listed participant's role SHALL be `Contributor` when its share permission is read-write and read-only otherwise; the viewer's own row SHALL take its role from the viewer's access, which also requires the home to be editable.

#### Scenario: Unshared home
- **WHEN** an owner opens details of a home that has never been shared
- **THEN** Members shows one row, `You`, with the detail `Owner`

#### Scenario: Pending participant
- **WHEN** a share has one accepted contributor and one pending participant
- **THEN** Members lists the owner and the contributor, and the pending participant appears only under Invitations

#### Scenario: Own row follows access
- **WHEN** the viewer's share permission is read-write but the home cannot be edited
- **THEN** the viewer's own row shows `Read-only access`, not `Contributor`

### Requirement: Who is listed in Members
Removed participants SHALL be omitted, pending participants SHALL be listed under Invitations (participants whose acceptance is unknown stay in Members), and members SHALL be ordered owner first, then the current user, then by title compared localized and case-insensitively, with participant ID as tie-break.

#### Scenario: Who is listed in Members
- **WHEN** a participant's acceptance is unknown
- **THEN** it is listed in Members, not under Invitations

#### Scenario: Owner first
- **WHEN** a contributor `Amy` views a home owned by `Zed` with member `Bea`
- **THEN** Members lists `Zed`, then `Amy · You`, then `Bea`

### Requirement: Unsupported shares are refused
The app SHALL accept a share only when it has no public permission and the current user is an accepted owner or private user whose role matches the store it was read from. Otherwise it SHALL keep the home's data and hide members and member actions. A share whose participant IDs are empty or repeated, or that has other than one owner, SHALL be refused the same way.

#### Scenario: Public permission
- **WHEN** a home's share has public read permission
- **THEN** Home details shows `This home’s access settings are not supported. Its groceries have been retained.` with `Check again`, and no members or member actions

#### Scenario: Two owners
- **WHEN** a share lists two owners
- **THEN** Home details shows `This home’s access settings are not supported. Its groceries have been retained.` with `Check again`, and no members or member actions

### Requirement: Member titles
A member's title (`shopping.home.member.<participantID>`) SHALL be their email, else their name, else `Owner`, `Contributor` or `Member`; a pending participant SHALL read `Invitation pending`. The current user's row SHALL read `<label> · You` when an email or name is known, else `You`.

#### Scenario: Email before name
- **WHEN** a member has the email `sam@example.com` and the name `Sam`
- **THEN** the row title reads `sam@example.com`

#### Scenario: Current user with a name
- **WHEN** the current user's participant name is `Ana`
- **THEN** their row reads `Ana · You`

### Requirement: Member detail lines
The detail line SHALL show the role (`Owner`, `Contributor`, `Read-only access`) unless it repeats the title; a pending participant SHALL show a role only when read-only. A participant whose acceptance is unknown SHALL add `Checking acceptance`. A joined member invited by name SHALL show `Invited as <name>` when the name differs from their email and iCloud name.

#### Scenario: Named invitation joined
- **WHEN** `Ana Lee` was invited by name and joins with the iCloud name `Ana` and no email
- **THEN** her row shows `Ana`, `Contributor`, and `Invited as Ana Lee`

#### Scenario: Unnamed owner
- **WHEN** a member views a home whose owner shares no name or email
- **THEN** the owner's row reads `Owner` with no detail line

### Requirement: Capabilities by access
Owners SHALL invite, rename, remove members, cancel invitations and delete the home. Contributors SHALL rename the home and leave it, but SHALL NOT invite or remove others. Read-only members SHALL NOT rename or invite, and SHALL be able to leave. `Leave Home` SHALL appear only on a home the user does not own, read from the server.

#### Scenario: Read-only member
- **WHEN** a read-only member opens Home details
- **THEN** there is no rename or invite control, and `Leave Home` is available

#### Scenario: Owner
- **WHEN** the owner opens Home details
- **THEN** there is no `Leave Home` button

### Requirement: Member actions menu
A member row SHALL have an actions menu (`shopping.home.memberActions.<participantID>`, labelled `Actions for <title>`) only for an owner viewing another, non-owner member. Because pending participants are listed under Invitations, the menu SHALL offer `Remove member` (`shopping.home.remove.<participantID>`), whatever the member's role.

#### Scenario: Owner's own row
- **WHEN** the owner views Members
- **THEN** their own row has no actions menu

### Requirement: Legacy pending attempt menu
When an older pending attempt from the legacy invitation journal names a listed member, the menu SHALL instead offer `Continue invitation`, `Retry sharing preparation` or `Check members again`, and `Cancel invitation`. Cancelling and re-sharing a pending participant SHALL otherwise happen on its invitation page (home-invitations).

#### Scenario: Legacy pending attempt menu
- **WHEN** an older pending attempt from the legacy journal names a listed member
- **THEN** that member's menu offers `Continue invitation`, `Retry sharing preparation` or `Check members again`, and `Cancel invitation`

### Requirement: Remove a member or cancel an invitation
Removing or cancelling SHALL need confirmation, and the owner and current user SHALL never be targets. On confirm (`shopping.home.confirmRemoval`) the removal SHALL be recorded privately first, then applied to the share only if its members and change tag still match. A participant with a recorded removal SHALL never be shared again.

#### Scenario: Cancel confirmation
- **WHEN** the owner taps `Cancel invitation` for the named invitation `Ana Lee`
- **THEN** the alert reads `Cancel invitation to “Ana Lee”?` with `This link will no longer let someone join.`, `Cancel Invitation` and `Keep Invitation`

#### Scenario: Cancel an unnamed invitation
- **WHEN** the owner cancels a pending participant with no name or email
- **THEN** the alert title reads `Cancel invitation?`

#### Scenario: Remove confirmation
- **WHEN** the owner taps `Remove member` for `Sam` in `Garofalo Home`
- **THEN** the alert reads `Remove “Sam”?` with `They’ll lose access to “Garofalo Home”.`, `Remove Member` and `Cancel`

#### Scenario: Keep the invitation
- **WHEN** the owner taps `Keep Invitation`
- **THEN** nothing is recorded and the invitation remains

### Requirement: Unconfirmed removals retry on request
A recorded removal whose participant is still on the share SHALL show `Sharing changes pending` to the owner, with `Retry recorded removals` (`shopping.home.retryRemovals`) when it needs another attempt and `Check members again` otherwise. A failed removal SHALL show its error, then refresh without repeating the change.

#### Scenario: Removal not yet observed
- **WHEN** a removal was sent but the next read still shows the participant
- **THEN** Home details shows `Sharing changes pending` with `Retry recorded removals`

#### Scenario: Removed participant reappears
- **WHEN** a participant whose removal had completed is seen on the share again
- **THEN** the removal is reopened and applied again on the next members refresh

### Requirement: Unattempted removals apply on refresh
A recorded removal not yet attempted (new, imported from another owner device, or reopened because its participant was seen again after a completed removal) SHALL be applied on the next members refresh without a tap. Only a removal already attempted but not observed SHALL wait for `Retry recorded removals`.

#### Scenario: Unattempted removals apply on refresh
- **WHEN** a removal recorded on another owner device arrives
- **THEN** it is applied on the next members refresh without a tap

### Requirement: Home details stay current
Home details SHALL refresh members on appear, on pull-to-refresh and when the app becomes active, coalescing concurrent reads so an older read cannot overwrite a newer command's result. While members are not from a current read it SHALL offer `Check members again`. A refresh failure SHALL appear in the Sharing section with `Check again`.

#### Scenario: Offline refresh
- **WHEN** Home details refreshes while offline
- **THEN** the cached members and actions remain and the error reads `iCloud couldn’t be reached. Check your connection and try again.`

### Requirement: Lost authority withdraws member actions
Losing ownership or access, an unsupported share, a membership change or an account change SHALL hide members and withdraw member and leave actions until a matching refresh succeeds. Connectivity and service errors SHALL keep the cached members and actions.

#### Scenario: Account changed
- **WHEN** the iCloud account changes while Home details is open
- **THEN** members and their actions disappear until a refresh for the new account matches

#### Scenario: Lost access on the members screen
- **WHEN** Home details refreshes for a home whose access was recorded as lost
- **THEN** it shows `You no longer have access to this shared home.` and hides members

### Requirement: CloudKit error messages
Sharing commands on Home details SHALL describe CloudKit failures by kind, and SHALL fall back to `iCloud couldn’t complete this sharing action (error <code>). Try again.` for other codes, `This home’s saved sharing information could not be read or updated (error <code>). Try again.` for local data errors and `This home action couldn’t be completed. Try again.` otherwise.

#### Scenario: Not the owner
- **WHEN** a member who is not the owner attempts an invitation command
- **THEN** the error reads `Only this home’s owner can manage invitations.`

#### Scenario: Storage full
- **WHEN** a sharing action fails because iCloud storage is full
- **THEN** the error reads `Your iCloud storage is full. Free up space in iPhone Settings, then try again.`

#### Scenario: Not signed in
- **WHEN** a sharing action fails because no iCloud account is signed in
- **THEN** the error reads `Sign in to iCloud in iPhone Settings, then try again.`

#### Scenario: Busy
- **WHEN** iCloud is unavailable, rate-limited or the zone is busy
- **THEN** the error reads `iCloud is busy. Try again in a moment.`

#### Scenario: Permission
- **WHEN** iCloud refuses the action for permission
- **THEN** the error reads `iCloud did not allow this sharing action. Check this home’s access and try again.`

#### Scenario: Missing share
- **WHEN** iCloud reports an unknown item or missing zone
- **THEN** the error reads `iCloud couldn’t find this home’s sharing information. Check members again.`

### Requirement: Membership error messages
The CloudKit messages above and the membership errors in this and the next requirement SHALL also be used for home deletion (home-lifecycle). Membership errors SHALL read: `Enter a name for the person you’re inviting.` (no invitation name); `Only this home’s owner can manage invitations.`; `Your home or iCloud account changed. Return to the original home to continue.`; `Inviting someone requires iOS 18 or later.`; `Sharing is not ready yet. Check again before inviting someone.`

#### Scenario: Sharing not ready
- **WHEN** an invitation command finds that sharing is not ready
- **THEN** the error reads `Sharing is not ready yet. Check again before inviting someone.`

### Requirement: More membership error messages
The remaining membership errors SHALL read: `The home’s membership changed. Review it before continuing.`; `The invitation link is not available yet. Check the same invitation again.`; `This invitation is no longer available. Refresh this home’s members.`; `The saved invitation could not be verified. Your home and its members have been retained.`; `This invitation attempt was cancelled. It will not be sent again.`; `There are no other members or invitations to remove.` 

#### Scenario: Nobody left to remove
- **WHEN** the owner removes members when no one else is left
- **THEN** the error reads `There are no other members or invitations to remove.`

### Requirement: Leave a home
An accepted, non-owner member SHALL be able to leave with `Leave Home` (`shopping.home.leave`) after confirming. Leaving SHALL record the leave and block the home's effects in one private save, then purge that exact shared zone at most once. The personal cart and history SHALL be kept, no other home SHALL be selected automatically, and Home details SHALL then show the leave's stage (`shopping.home.leaveStatus`).

#### Scenario: Confirmation
- **WHEN** a contributor taps `Leave Home` in `Garofalo Home`
- **THEN** the alert reads `Leave “Garofalo Home”?` with `You’ll need another invite to rejoin.`, `Leave Home` (`shopping.home.confirmLeave`) and `Cancel` (`shopping.home.cancelLeave`)

#### Scenario: Unsent checkouts and undos
- **WHEN** the member confirms leaving while a checkout or undo for this home has not been published
- **THEN** the alert also reads `Unsent checkouts and undos won’t reach this home.`

#### Scenario: Not an accepted member
- **WHEN** a participant who has not accepted opens Home details
- **THEN** `Leave Home` is disabled, and a leave attempted anyway fails with `Only an accepted member can leave this home.`

#### Scenario: Shared zone holds another home
- **WHEN** the shared zone contains another home
- **THEN** the leave fails with `This shared zone contains another home. Leaving it is unavailable.`

#### Scenario: Uncertain outcome
- **WHEN** the leave cannot be shown complete after submission: the recording save returns no confirmation, the purge returns no zone or a different zone, or home data is still present after the purge
- **THEN** the error reads `Leaving this home is still being verified. Your cart and history are retained.`

#### Scenario: iCloud error during the leave
- **WHEN** the purge or membership call fails with a CloudKit error
- **THEN** the error uses the CloudKit error messages above, such as `iCloud is busy. Try again in a moment.`

#### Scenario: Another leave of the same zone unfinished
- **WHEN** the member tries to leave while an earlier leave of the same shared zone is unresolved
- **THEN** the leave fails with `An earlier leave of this home is unfinished. Finish it from Homes first.`

### Requirement: Unfinished leaves are only checked
A submitted leave SHALL only be checked afterwards, completing when the shared zone is gone and no local home data remains; it SHALL never be purged again. A recorded but unsubmitted leave SHALL be finished only on the device and store where it started, with a verified account. A submitted leave from another device SHALL NOT be checked on this one.

#### Scenario: Crash during leave
- **WHEN** the app is killed after the leave is submitted
- **THEN** Homes shows `Leaving this home is still being confirmed.` and the app re-checks without purging again

#### Scenario: Leave on another device
- **WHEN** a recorded leave from the iPhone appears on the iPad
- **THEN** the iPad shows `Finish the confirmed leave on the device where you started it.` and no `Finish leaving`

### Requirement: Leaving homes section
Homes SHALL show a `Leaving homes` section listing each unfinished leave by home name with its stage text, `Finish leaving` where allowed, otherwise a hint, and `Check leave status again` (`shopping.home.checkLeaveStatus`) showing `Checking leave status…` while it runs.

#### Scenario: Recorded leave on this device
- **WHEN** a recorded leave cannot be finished because iCloud is unavailable on its own device
- **THEN** it reads `Leaving this home is not finished.` with `Connect to iCloud to finish leaving on this device.`

#### Scenario: Finish fails
- **WHEN** `Finish leaving` fails
- **THEN** the section shows `Leaving could not be finished. Your personal cart and history remain saved. Check again when you are connected.`

#### Scenario: Check not confirmed
- **WHEN** a check cannot confirm a submitted leave
- **THEN** the section shows `iCloud has not confirmed leaving this home. Your personal cart and history remain saved.`

#### Scenario: Status unreadable
- **WHEN** the saved leave records cannot be read
- **THEN** the section shows `Saved leave status could not be checked. Your personal cart and history remain saved.`

### Requirement: Rejoining needs an explicit grant
After a loss of access or a leave, the app SHALL resume publishing household effects for that home only after an explicit `Open` that records a grant covering the current blocks. A native access refresh SHALL never create a grant. A read-only rejoin SHALL NOT restore publication. Effects captured before the leave or loss follow personal-checkout's Effects from an earlier membership are not sent.

#### Scenario: Re-invited member
- **WHEN** a member who left accepts a new invitation and opens the home
- **THEN** new cart activity publishes, and checkouts from before the leave do not

### Requirement: Native access classification
The app SHALL read a shared home's current share to classify access: an unknown item, permission failure or missing zone on a known share, or a non-accepted current participant, SHALL record lost; read-only permission SHALL record read-only; read-write SHALL record writable. Other errors SHALL record nothing. Access SHALL be re-read on foreground, on `Check status` and after imports that need it. A loss SHALL override later writable observations.

#### Scenario: Network error
- **WHEN** the access read fails because the device is offline
- **THEN** the recorded access is unchanged and household changes wait to publish

#### Scenario: Concurrent readers
- **WHEN** two foreground triggers ask for access at once
- **THEN** they share one native read

### Requirement: Native access controls household writes
Household writes SHALL be refused while access is read-only or lost or the access record forbids publication, and SHALL also respect CloudKit's own permission checks. Owned and local homes SHALL NOT be restricted by this check. Private cart data and recovery history SHALL stay usable.

#### Scenario: Owner revokes access
- **WHEN** the owner removes a member and the member's app refreshes access
- **THEN** the member's household edits are refused and their private cart stays usable

### Requirement: Command feedback beside the command
Home details SHALL show a command's progress (identifier `shopping.home.progress`, or `shopping.home.invitation.progress` for named-invitation commands) and its failure (identifier `shopping.home.error`) in the section holding its button: invitation commands in Invitations, leaving in Leave Home, deletion in the deletion section, member removal in Members. If that section is hidden, they SHALL appear in Members. A named-invitation failure SHALL show on its invitation page or name sheet instead.

#### Scenario: Failed leave
- **WHEN** a member's `Leave Home` fails
- **THEN** the failure appears in the section with `Leave Home`, not at the bottom of the list

#### Scenario: Removal progress
- **WHEN** the owner confirms removing a member
- **THEN** `Checking membership…` and then `Updating membership…` appear in Members, not in the Sharing section

#### Scenario: Failed named invitation
- **WHEN** creating a named invitation from the name sheet fails
- **THEN** the failure shows on the name sheet and Home details shows no `shopping.home.error` for it
