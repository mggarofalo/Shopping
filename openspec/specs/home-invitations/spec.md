# home-invitations Specification

## Purpose

Covers sharing a home: provisioning its single private share, the owner's named single-use invitation links, and receiving and joining an invitation as the recipient. Behaviour here is proven by local tests and simulated replicas; live sharing between two real iCloud accounts is not yet proven on physical devices.

## Requirements

### Requirement: One private share per home
An owner home SHALL be shared through one private CloudKit share, created only when an invitation first needs it and reused afterwards. Concurrent requests for the same home SHALL join one request. A new share SHALL have no public permission and SHALL be titled with the home name at creation. After a rename, and whenever the owner's device reads the home's members from iCloud, a title that differs from the saved name SHALL be updated without delaying or failing either.

#### Scenario: Second invitation
- **WHEN** the owner creates a second invitation for a home that is already shared
- **THEN** the existing share is reused and no second share is created

#### Scenario: Renamed after sharing
- **WHEN** the owner renames a shared home from `Home` to `Garofalo Home`
- **THEN** the share's title becomes `Garofalo Home`, and a new recipient sees `Joining Garofalo Home…`

#### Scenario: Contributor renames
- **WHEN** a contributor renames the shared home
- **THEN** the share's title is updated the next time the owner's device reads the home's members, for example when the owner opens Home details

#### Scenario: Title update failed
- **WHEN** the owner renames a shared home offline, so the title cannot be saved
- **THEN** the title is updated the next time the owner's device reads the home's members

### Requirement: Only the owner prepares a share
Only the owner of a home listed with owner access SHALL prepare its share, and never while a home deletion is in progress. A share returned by CloudKit without the owner as current user SHALL be rejected.

#### Scenario: Deletion in progress
- **WHEN** an invitation is created while a home deletion is running
- **THEN** it fails with `Only the home’s owner can prepare or manage sharing.`

### Requirement: Share creation is recorded and never replaced
The app SHALL record that it is attempting to create a share before calling CloudKit, and SHALL never replace a recorded share identity. After a creation error it SHALL look once for a share that was created anyway. An interrupted attempt with no share found SHALL be retried only when the owner asks.

#### Scenario: Lost callback
- **WHEN** CloudKit creates the share but the app loses the callback
- **THEN** the next attempt finds and records that share and creates no second one

#### Scenario: Interrupted attempt
- **WHEN** a share attempt was interrupted and no share is found
- **THEN** the command fails with `Sharing preparation was interrupted. Retry preparing sharing for this same home.` and the invitation's button reads `Retry sharing preparation`

#### Scenario: Recorded share not yet visible
- **WHEN** a share identity is recorded but the share cannot be found yet
- **THEN** the command fails with `The existing share is still being recovered. Wait for iCloud and check again.`

### Requirement: Shared data is validated first
Before sharing, the app SHALL check every object reachable from the home, including archived data. Only households, lists, stores, categories, people, items, needs, clear operations and household cart records SHALL be shared. Any other object, an object from another home, store or list, or a zero or duplicate UUID SHALL stop sharing and keep the data.

#### Scenario: Cart record reachable
- **WHEN** a private cart record or legacy cart review is linked into a home's object graph
- **THEN** sharing stops with `Sharing stopped to protect private cart data. Your groceries and carts are retained.`

#### Scenario: Unknown data type
- **WHEN** the home holds an object type this version does not share
- **THEN** sharing stops with `This version cannot safely share all of this home’s data. Update the app before sharing.`

#### Scenario: Home still loading
- **WHEN** the home's list has not arrived yet
- **THEN** sharing stops with `This home is still loading. Wait for iCloud, then try sharing again.`

#### Scenario: Object from another home
- **WHEN** a reachable object belongs to another home or store, or a need belongs to another list
- **THEN** sharing stops with `Some saved data belongs to a different home. Sharing is unavailable; your groceries are retained.`

#### Scenario: Conflicting identities
- **WHEN** a reachable object has the all-zero UUID, or two objects of one type other than household cart records share a UUID
- **THEN** sharing stops with `This home’s saved identities conflict. Sharing is unavailable; your groceries are retained.`

#### Scenario: Public share returned
- **WHEN** CloudKit returns a new share with public permission
- **THEN** preparation fails with `This home has unexpected public sharing permissions. Its invitations are unavailable.`

### Requirement: Later objects join the existing share
Objects inserted into a shared owner home after the share exists SHALL be associated with that share in the background, coalescing passes. An object already in a different share SHALL be reported, not moved. Pending association SHALL survive relaunch, an account change SHALL stop it without losing the record, and `Check status` SHALL retry it.

#### Scenario: New grocery in a shared home
- **WHEN** the owner adds a grocery to a shared home
- **THEN** the grocery is associated with the home's share

#### Scenario: Association fails
- **WHEN** an association pass fails
- **THEN** the pending association is retained and Sharing status shows `Couldn’t prepare sharing`

### Requirement: Invitations section for the owner
Home details SHALL show an `Invitations` section only while the latest membership read gives owner access (or, before the first read, the Homes list does) and members are shown. It SHALL list each non-terminal named invitation with its name and status, each pending participant with no named record, and an invite control. Contributors and read-only members SHALL NOT see the section.

#### Scenario: Owner
- **WHEN** the owner opens Home details on iOS 18
- **THEN** the section shows `Invite someone` (`shopping.home.invite`) and the footer `Each invitation is for one person.`

#### Scenario: Contributor
- **WHEN** a contributor opens Home details
- **THEN** there is no `Invitations` section and no `Invite someone` button

#### Scenario: iOS 17 owner
- **WHEN** an owner on iOS 17 opens Home details
- **THEN** the section shows `Inviting someone requires iOS 18 or later.` in place of `Invite someone`

### Requirement: Older unnamed invitations stay manageable
A pending participant with no named record SHALL appear in the Invitations section as `Unnamed invitation` with `Review`, and its page SHALL let the owner name it, share it again and cancel it. An unfinished invitation attempt from an older build SHALL appear as `Invitation pending` with `Continue invitation` and `Cancel invitation`.

#### Scenario: Review an unnamed invitation
- **WHEN** the owner taps an `Unnamed invitation`
- **THEN** its page says `This invitation hasn’t been named.` with `Name invitation`, `Share invitation again` and `Cancel invitation`

#### Scenario: Name an older invitation
- **WHEN** the owner names an unnamed pending invitation `Sam`
- **THEN** it appears as a named invitation `Sam` with the same participant and link

### Requirement: Invitations are named first
`Invite someone` SHALL open a form titled `Invite someone` that asks for a name before any CloudKit work. The name SHALL be saved privately with runs of whitespace collapsed to one space and case kept, then the link SHALL be created straight away; closing the form SHALL open the new invitation's page. Name matching SHALL ignore case and whitespace runs.

#### Scenario: Blank name
- **WHEN** the `Name` field (`shopping.home.invitation.name`) under `Who are you inviting?` is blank
- **THEN** `Create invitation` (`shopping.home.invitation.create`) is disabled and the footer adds `Enter a name to continue.`

#### Scenario: Footer
- **WHEN** the form is open
- **THEN** the footer says `Give this invitation a name so you can find it later. This name doesn’t restrict who can use the link.`

#### Scenario: Duplicate name
- **WHEN** an active invitation `Ana Lee` exists and the owner types `ana  lee`
- **THEN** the form lists it under `Existing invitations` with `Open existing invitation`, and `Create invitation` is disabled

#### Scenario: Creation fails
- **WHEN** the link cannot be created after the name was saved
- **THEN** the invitation remains with status `Draft`, and retrying uses the same invitation

#### Scenario: Rename to a taken name
- **WHEN** the owner renames an invitation to the name of another active invitation
- **THEN** the form shows `There is already an invitation with this name. Open it or use a distinguishing name.`

### Requirement: Invitation name drafts
A typed name SHALL be kept as a name-only draft under the rules in editor-drafts: it SHALL survive a home switch or relaunch, and SHALL be discarded when the form is closed or saved.

#### Scenario: Invitation name drafts
- **WHEN** the owner types `Sam` in `Invite someone` and taps `Close`, then opens `Invite someone` again
- **THEN** the field is empty

### Requirement: Renaming an invitation
Renaming an invitation SHALL use a form titled `Invitation name` with `Save` (still `shopping.home.invitation.create`) and `Close`. Naming an unnamed invitation SHALL take over the identity of a single unbound draft with the same name, and SHALL fail with the name-conflict message when more than one active record matches or the match is bound.

#### Scenario: Renaming an invitation
- **WHEN** the owner taps `Edit invitation name` on `Ana`
- **THEN** a form titled `Invitation name` opens with `Save` and `Close`

### Requirement: Each invitation is one single-use link
Creating a link SHALL add one anonymous participant with read-write access to the home's share, after recording the binding privately. The add SHALL succeed only if the share's members and change tag still match what the app read. The link SHALL be shareable only while its participant is pending and no removal covers it.

#### Scenario: Uncertain add
- **WHEN** the add call fails but the participant appears on refresh
- **THEN** that same participant's link is used and no second participant is created

#### Scenario: Participant never appears
- **WHEN** a submitted add never shows its participant
- **THEN** the command fails with `iCloud has not confirmed this invitation. Check it again before creating another.` on every retry until the owner cancels it

#### Scenario: Unconfirmed link blocks other invitations
- **WHEN** an earlier invitation's link is still unconfirmed and the owner creates a link for a different invitation
- **THEN** it fails with `iCloud has not confirmed this invitation. Check it again before creating another.` until the earlier link is confirmed by `Check invitation`, seen accepted or absent on a members refresh, or cancelled

#### Scenario: Already accepted
- **WHEN** the owner shares again an invitation whose participant has accepted
- **THEN** the command fails with `This invitation has already been accepted. Create a new invitation for another person.`

### Requirement: Invitation status
An invitation's page SHALL show its name as the title and one status (`shopping.home.invitation.status.<id>`), chosen in this order: `Joined`, `Multiple links need review`, `Cancelling invitation…`, `Invitation cancelled`, `Invitation closed`, `Draft`, `Ready to share` (pending, never handed off), `Waiting to join` (pending, handed off) or `Check invitation`.

#### Scenario: Ready
- **WHEN** a link has been created and not yet shared
- **THEN** the status reads `Ready to share`

#### Scenario: Joined
- **WHEN** the invited person has accepted
- **THEN** the status reads `Joined` and the page shows `Joined as <member label>`

#### Scenario: Invitation gone
- **WHEN** the owner opens an invitation page whose record is gone, or whose members are hidden
- **THEN** the page says `This invitation is no longer available.`

#### Scenario: Members refreshing
- **WHEN** an invitation page is open while members are being read in the background
- **THEN** it shows no progress row; the page updates when the read finishes

### Requirement: Terminal invitations leave the list
An invitation SHALL become terminal, and leave the Invitations list, when every link it bound has been accepted or has a recorded removal, or when its draft is removed. A terminal invitation's page SHALL offer no share, create or cancel action.

#### Scenario: Accepted
- **WHEN** the invited person joins and the owner refreshes Home details
- **THEN** the invitation reads `Joined` and leaves the Invitations list

#### Scenario: Cancelled
- **WHEN** the owner confirms cancelling an invitation
- **THEN** it leaves the Invitations list, and its page reads `Cancelling invitation…` until the participant is gone, then `Invitation cancelled`

### Requirement: Invitation page actions
Invitations SHALL be listed by record UUID; a record bound to a different share SHALL be left out. While an invitation is neither joined nor terminal, its page SHALL offer on iOS 18 one primary action: `Share invitation` or `Share again` when shareable; otherwise `Create invitation`, `Check invitation` or `Retry sharing preparation`, unless a cancellation is in progress.

#### Scenario: iOS 17
- **WHEN** the owner opens an invitation on iOS 17
- **THEN** the page says `Inviting someone requires iOS 18 or later.`

#### Scenario: Older invitation on iOS 17
- **WHEN** the owner taps `Continue invitation` on an older pending invitation on iOS 17
- **THEN** an alert titled `Inviting someone requires iOS 18 or later.` offers `OK`

#### Scenario: Interrupted preparation in Members
- **WHEN** sharing preparation was interrupted and no named invitation exists, or an older pending attempt is listed
- **THEN** Home details lists a pending row (`shopping.home.pendingInvitation`) reading `Sharing preparation interrupted`, with an `Invitation actions` menu offering `Retry sharing preparation`

#### Scenario: Remove a draft
- **WHEN** the owner taps `Remove draft` on an invitation with no link
- **THEN** the draft is discarded, its name becomes free to reuse, and the page closes

#### Scenario: Rename keeps the link
- **WHEN** the owner renames a bound invitation from `Ana` to `Ana Lee`
- **THEN** the same participant and link remain and the page title reads `Ana Lee`

### Requirement: Ending an invitation
A bound invitation SHALL end only through `Cancel invitation`; a draft SHALL be removed with `Remove draft`. `Edit invitation name` SHALL rename the label only.

#### Scenario: Ending an invitation
- **WHEN** the owner opens an invitation that has a link
- **THEN** it offers `Cancel invitation` and no `Remove draft`

### Requirement: One Home details command at a time
Membership and invitation commands on Home details SHALL share one lock, so only one runs at a time, and only one sheet or confirmation SHALL be presented. A failure SHALL stay with the kind of command that produced it.

#### Scenario: Creating
- **WHEN** the owner creates an invitation
- **THEN** progress reads `Saving invitation…` and then `Creating invitation…`, and other Home commands are disabled until it ends

### Requirement: Command progress labels
While a command runs, a progress label SHALL show (identifier `shopping.home.progress` on Home details and `shopping.home.invitation.progress` on invitation pages and the name form): `Saving name…` (home rename), `Creating invitation…` (creating a link), `Checking invitation…` (`Check invitation`), `Preparing sharing…` (`Retry sharing preparation`), `Preparing invitation…` (`Share invitation`, `Share again`, `Share invitation again`), and the labels in the next requirement.

#### Scenario: Command progress labels
- **WHEN** the owner taps `Leave Home` and confirms
- **THEN** progress reads `Preparing to leave…` and then `Leaving home…`

### Requirement: More command progress labels
The other command progress labels SHALL be `Checking membership…` (preparing a removal), `Updating membership…` (removing), `Preparing to leave…`, `Leaving home…`, `Preparing to delete…`, `Deleting home…`, `Checking deletion…`, `Saving invitation…`, `Saving invitation name…`, `Preparing to cancel…` (preparing a cancellation) or `Removing draft…`.

#### Scenario: More command progress labels
- **WHEN** the owner confirms removing a member
- **THEN** progress reads `Checking membership…` and then `Updating membership…`

### Requirement: Two links under one name
When one named invitation is bound to more than one participant, or two active records share one normalised name, the page SHALL explain the conflict and give each link its own `Link <n>` section with its state, `Ready to share` when its participant is pending and `Awaiting confirmation` otherwise, and per-link `Share this link` (pending only) and `Cancel this link`.

#### Scenario: Conflict text
- **WHEN** an invitation is bound to two participants
- **THEN** the status reads `Multiple links need review` and the page says `More than one invitation was prepared with this name. Review each link and use distinct names.`

#### Scenario: One of two links accepted
- **WHEN** one of two links under `Ana` is accepted
- **THEN** that link reads `Joined as <label>` and the other can still be cancelled on its own

### Requirement: Per-link shares record no handoff
A per-link share SHALL record no handoff, so it never updates `Last share activity` or `Waiting to join`; the same holds for `Share invitation again` on an older pending participant.

#### Scenario: Per-link shares record no handoff
- **WHEN** the owner taps `Share this link` and completes the share sheet
- **THEN** `Last share activity` and the status do not change

### Requirement: Sharing the link
`Share invitation` or `Share again` SHALL open the system share sheet with the message `Join my home on Milk and Bananas.`, the link, and the subject and link title `Milk and Bananas invitation`; Copy and Add to Reading List SHALL receive only the link. Completing the share sheet SHALL record a handoff; cancelling it SHALL record nothing; a share-sheet error SHALL be shown on the page.

#### Scenario: Footer
- **WHEN** an unjoined invitation's page is open
- **THEN** its footer reads `Anyone with this link can join. One person per link.`

#### Scenario: Handoff
- **WHEN** the owner shares a ready invitation through Messages
- **THEN** the status becomes `Waiting to join` and the page shows `Last share activity` with the date and `Sharing activity doesn’t confirm delivery or that someone read the invitation.`

#### Scenario: Share sheet cancelled
- **WHEN** the owner closes the share sheet without sending
- **THEN** the status stays `Ready to share`

### Requirement: Invitation records converge across owner devices
Named invitation records SHALL be an append-only, owner-private history (named, renamed, bound, handoff, accepted, discarded) that merges across the owner's devices, with the latest name winning.

#### Scenario: Two owner devices
- **WHEN** the owner names an invitation on the iPhone and opens Home details on an iPad
- **THEN** the same named invitation appears with its status

### Requirement: Receiving an invitation
Opening an invitation link, at cold or warm launch, SHALL save it to an app-wide inbox before the account is known. Inbox problems SHALL NOT be shown as their own text: they surface only as `Invitation needs attention` in Sharing status (see sharing-status). The inbox SHALL accept one invitation at a time, only for the verified account and its shared store, and SHALL take the home name from the share's title.

#### Scenario: Link cannot be saved
- **WHEN** the link cannot be saved to the inbox
- **THEN** Sharing status shows `Invitation needs attention` with `Review the invitation to retry or return to your current home. Saved data and drafts are retained.`, and `Open invitation` only when an undismissed invitation exists

#### Scenario: Relaunch mid-join
- **WHEN** the app is killed while joining
- **THEN** after relaunch the invitation shows `Couldn’t Join` with `Try again.` and `Retry`, and is not accepted again automatically

#### Scenario: Link opened again
- **WHEN** the recipient reopens a link for a home that has already been imported
- **THEN** the same entry offers Open again without a second acceptance

#### Scenario: Link opened again with a pending participant
- **WHEN** a re-delivered link for an entry that is loading or ready still carries a pending participant
- **THEN** the entry is queued again and the invitation is accepted again

### Requirement: Receiving the same invitation again
Receiving the same invitation again SHALL reuse its entry and request Open again. A home SHALL be ready only when exactly one imported household with its list maps to the accepted share.

#### Scenario: Receiving the same invitation again
- **WHEN** the recipient opens the same link twice
- **THEN** one inbox entry exists and Open is requested again

### Requirement: Opening a joined home
A newly opened link SHALL request navigation: when its home becomes ready the app SHALL open it automatically, unless the recipient chose `Not Now`, made a newer home choice or changed account. Only the most recent such invitation SHALL open automatically; earlier ones SHALL wait for an explicit `Open`. A deferred ready invitation SHALL show a banner (`shopping.home.invitationReady`) with `Open`.

#### Scenario: Link opened, home imports
- **WHEN** the recipient opens a link and the home finishes importing
- **THEN** the sheet shows `Opening <name>…` and the app opens that home without another tap

#### Scenario: Not Now
- **WHEN** the recipient taps `Not Now` and the home later finishes importing
- **THEN** the current home stays open and the banner reads `<name> is ready` with `Open`

#### Scenario: Open fails
- **WHEN** opening the ready home fails from the banner
- **THEN** an alert `Couldn’t open home` says `Couldn’t open home. Try again.` with `OK`

#### Scenario: Open fails from the sheet
- **WHEN** opening the ready home fails from the Invitation sheet
- **THEN** the sheet shows `Couldn’t Join` with `Couldn’t open home. Try again.` and `Retry`, which runs the join again

### Requirement: Invitation sheet progress
The recipient's `Invitation` sheet SHALL show one state title (`shopping.invitation.state`) for a healthy join: `Joining <name>…` or `Loading <name>…` with progress, `Opening <name>…`, or `<name> is ready` with `Open`. A missing share title SHALL read `Home`. The sheet SHALL close with `Not Now` (`shopping.invitation.notNow`), or `Close` while a home replacement is running.

#### Scenario: Ready
- **WHEN** the joined home has finished importing after `Not Now`
- **THEN** the sheet shows `<name> is ready` with `Open`

#### Scenario: No title
- **WHEN** the share has no title
- **THEN** the sheet shows `Joining Home…`

### Requirement: Closing the Invitation sheet pauses the join
Closing the `Invitation` sheet with `Not Now`, or by swiping it away when no replacement is running, during an active join SHALL withdraw its automatic opening without cancelling the join, and SHALL NOT present that invitation again by itself while the same join stays requested. If pausing fails, an alert titled `Couldn’t pause joining` SHALL say `Your join is still in progress.` with `Open Invitation`, which presents the invitation again.

#### Scenario: Pause fails
- **WHEN** the recipient taps `Not Now` and pausing the join fails
- **THEN** the alert `Couldn’t pause joining` says `Your join is still in progress.` with `Open Invitation`

#### Scenario: Join started from the device-local home
- **WHEN** the recipient opened a link while the device-local home was open and taps `Not Now`
- **THEN** the device-local home opens again while the join continues in the background

### Requirement: Returning to the device-local home after closing
When the join began while the device-local home was open, closing the sheet SHALL reopen the device-local home once no home is selected, the same verified (not cached) account is signed in and still matches that home, and no other invitation may open automatically; otherwise it SHALL wait and try again on the next store open.

#### Scenario: Returning to the device-local home after closing
- **WHEN** the recipient began joining from the device-local home and closes the sheet while a different iCloud account is signed in
- **THEN** the device-local home does not open, and the app tries again on the next store open

### Requirement: One root sheet at a time
The root screen SHALL present at most one of the Homes and Invitation sheets. A request for the other SHALL close the current sheet and present the new one after it has closed. The Homes sheet SHALL close when the open home changes away from an iCloud or device-local home, or when no homes remain.

#### Scenario: Invitation opened while Homes is open
- **WHEN** the Homes sheet is open and the user opens an invitation link
- **THEN** Homes closes and the Invitation sheet appears after it

### Requirement: Invitation sheet problems
The sheet SHALL show a problem state with a way forward: `Couldn’t Join` with `Retry` (`shopping.invitation.retry`), and `Details` for an acceptance failure; `Sign In to iCloud`; `Couldn’t Load Home` with `Check Again` (`shopping.invitation.checkAgain`); `Couldn’t Open Home`; or `Invitation unavailable` when the entry is gone. Acceptance failures SHALL wait for an explicit `Retry`.

#### Scenario: Link no longer valid
- **WHEN** iCloud cannot find the invitation
- **THEN** the sheet shows `Couldn’t Join` and `Details` says `iCloud could not find this invitation. Ask the owner for a new link.`

#### Scenario: Offline
- **WHEN** acceptance fails because the network is unavailable
- **THEN** `Details` says `iCloud could not be reached. Check your connection and try again.`

#### Scenario: Signed out
- **WHEN** joining failed and no iCloud account is verified
- **THEN** the sheet shows `Sign In to iCloud` with `Sign in in iPhone Settings, then return here.` and `Retry`

#### Scenario: Import problem
- **WHEN** the home was accepted but its groceries could not be loaded because of an iCloud or unexplained failure
- **THEN** the sheet shows `Couldn’t Load Home` with `Check your connection and try again.` and `Check Again`

#### Scenario: Loading refused by the app
- **WHEN** loading stops because an earlier leave of the same home is unfinished
- **THEN** the sheet shows `Couldn’t Load Home` with `Finish leaving this home before joining it again. Your personal cart and history are retained.` and `Check Again`

#### Scenario: Retry fails
- **WHEN** `Retry` or `Check Again` throws
- **THEN** the sheet shows `Couldn’t Join` with `Try again.`

### Requirement: Acceptance failure details
`Details` SHALL open an alert titled `Invitation details` with the failure text and `OK`.

#### Scenario: Acceptance failure details
- **WHEN** the recipient taps `Details` after a failed acceptance
- **THEN** an alert titled `Invitation details` shows the failure text with `OK`

### Requirement: Acceptance failure texts
The failure text SHALL be: `iCloud could not be reached. Check your connection and try again.` (network failure, iCloud busy or rate-limited); `iCloud could not find this invitation. Ask the owner for a new link.`; `Sign in to iCloud, then try the invitation again.` (not authenticated), or one of the next requirement's texts.

#### Scenario: Acceptance failure texts
- **WHEN** acceptance fails because the recipient is signed out of iCloud
- **THEN** the text is `Sign in to iCloud, then try the invitation again.`

### Requirement: More acceptance failure texts
The remaining failure texts SHALL be `Joining was cancelled. You can try again.`; `iCloud did not allow this invitation. Ask the owner to check your access.` (permission); `The invitation could not be completed. Try again or ask the owner for a new link.` (other iCloud errors); the app's own message for an app error that has one, such as an unfinished leave of the same home; otherwise `The invitation could not be completed. Check your iCloud account and try again.` (errors from outside iCloud).

#### Scenario: More acceptance failure texts
- **WHEN** acceptance fails because iCloud refuses permission
- **THEN** the text is `iCloud did not allow this invitation. Ask the owner to check your access.`

#### Scenario: Rejoin before leaving finishes
- **WHEN** acceptance is refused because an earlier leave of the same home is unfinished
- **THEN** the text is `Finish leaving this home before joining it again. Your personal cart and history are retained.`

### Requirement: No join while a leave is unfinished
Joining SHALL be refused while a leave of the same share zone is unresolved, and while private membership history is incomplete. The refusal SHALL be shown as an acceptance failure, and opening the home SHALL record no access grant.

#### Scenario: Rejoin too soon
- **WHEN** a member whose leave is still being confirmed opens a new invitation to the same home
- **THEN** joining is refused, the sheet shows `Couldn’t Join`, and `Details` says `The invitation could not be completed. Check your iCloud account and try again.`
