# home-invitations Specification

## Purpose

Covers sharing a home: provisioning its single private share, creating named single-use invitation links as the owner, and receiving and accepting invitations as the recipient.

## Requirements

### Requirement: One private share per home
An owner home SHALL be shared through one private CloudKit share, created only when first needed and reused afterwards. Concurrent requests for the same home SHALL join one request. A new share SHALL have no public permission and SHALL be titled with the home name. Only owners SHALL share, and never while the home is being deleted.

#### Scenario: Second invitation
- **WHEN** the owner creates a second invitation for a home that is already shared
- **THEN** the existing share is reused

### Requirement: Share creation is recorded and never replaced
The app SHALL record that it is attempting to create a share before calling CloudKit, and SHALL never replace a recorded share identity. After an error it SHALL look once for a share that was created anyway, and SHALL otherwise retry only when the user asks.

#### Scenario: Lost callback
- **WHEN** CloudKit creates the share but the app loses the callback
- **THEN** the next attempt finds and records that share and creates no second one

#### Scenario: Interrupted attempt
- **WHEN** a share attempt was interrupted and no share is found
- **THEN** the app says `Sharing preparation was interrupted. Retry preparing sharing for this same home.`

### Requirement: Shared data is validated first
Before sharing, the app SHALL check every object reachable from the home. Only households, lists, stores, categories, people, items, needs, clear operations and household cart records SHALL be shared. Objects from another home or store, a second list, or zero or duplicate UUIDs SHALL stop sharing. An existing share with public permission SHALL make invitations unavailable.

#### Scenario: Cart record reachable
- **WHEN** a private cart record is linked into a home's object graph
- **THEN** sharing stops with `Sharing stopped to protect private cart data. Your groceries and carts are retained.`

#### Scenario: Unknown data type
- **WHEN** the home holds an object type this version does not share
- **THEN** sharing stops with `This version cannot safely share all of this home’s data. Update the app before sharing.`

#### Scenario: Home still loading
- **WHEN** the home's list has not arrived yet
- **THEN** sharing stops with `This home is still loading. Wait for iCloud, then try sharing again.`

### Requirement: Later objects join the existing share
Objects inserted into a shared owner home after the share exists SHALL be associated with that share in the background, coalescing passes. An object already in a different share SHALL be reported, not moved. Pending association SHALL survive relaunch, and an account change SHALL stop it without losing the record.

#### Scenario: New grocery in a shared home
- **WHEN** the owner adds a grocery to a shared home
- **THEN** the grocery is associated with the home's share and reaches members

### Requirement: Only owners on iOS 18 create invitations
Home details SHALL show an `Invitations` section with `Invite someone` only to the owner, with the footer `Each invitation is for one person.` On iOS 17 the section SHALL show `Inviting someone requires iOS 18 or later.` and change nothing. Members and read-only members SHALL NOT see invitation controls.

#### Scenario: Contributor
- **WHEN** a contributor opens Home details
- **THEN** no `Invite someone` button is shown

### Requirement: Invitations are named first
`Invite someone` SHALL open a form asking `Who are you inviting?` with a `Name` field and `Create invitation`, disabled while the name is blank. The name SHALL be saved privately before any CloudKit work, with whitespace collapsed and case kept. The name SHALL label the invitation only and SHALL NOT restrict who can use the link.

#### Scenario: Duplicate name
- **WHEN** an active invitation `Ana Lee` exists and the owner types `ana  lee`
- **THEN** the form lists it under `Existing invitations` with `Open existing invitation` and Create is disabled

### Requirement: Each invitation is one single-use link
Creating an invitation SHALL add one anonymous one-time participant with read-write access to the home's share, after recording the binding privately. The add SHALL succeed only if the share's members and change tag still match what the app read. The link SHALL be shareable only while its participant is pending.

#### Scenario: Uncertain add
- **WHEN** the add call fails but the participant appears on refresh
- **THEN** that same participant's link is used and no second participant is created

#### Scenario: Participant never appears
- **WHEN** a submitted add never shows its participant
- **THEN** the invitation stays uncertain on every retry until the owner cancels it

### Requirement: Invitation status
The invitation page SHALL show its name and one status: `Joined`, `Multiple links need review`, `Cancelling invitation…`, `Invitation cancelled`, `Invitation closed`, `Draft`, `Ready to share`, `Waiting to join` or `Check invitation`. Joined and closed invitations SHALL leave the Invitations list.

#### Scenario: Accepted
- **WHEN** the invited person joins and the owner refreshes
- **THEN** the invitation reads `Joined` and leaves the Invitations list

### Requirement: Sharing the link
`Share invitation` (or `Share again`) SHALL open the system share sheet with `Join my home on Milk and Bananas.` and the link, with the footer `Anyone with this link can join. One person per link.` Completing the share sheet SHALL record a handoff; cancelling it SHALL record nothing.

#### Scenario: Handoff
- **WHEN** the owner shares a ready invitation through Messages
- **THEN** the status becomes `Waiting to join` and the page says `Sharing activity doesn’t confirm delivery or that someone read the invitation.`

### Requirement: Invitation records converge across owner devices
Named invitation records SHALL be an append-only, owner-private history (named, renamed, bound, handoff, accepted, discarded) that merges across the owner's devices. Renaming SHALL change only the label. A draft with no participant SHALL be removable with `Remove draft`; a bound invitation SHALL be ended only with `Cancel invitation`.

#### Scenario: Two owner devices
- **WHEN** the owner names an invitation on the iPhone and opens Home details on an iPad
- **THEN** the same named invitation appears with its status

#### Scenario: Older unnamed invitation
- **WHEN** a pending participant has no named record
- **THEN** it appears as `Unnamed invitation` and can be named, shared again or cancelled

### Requirement: Receiving an invitation
Opening an invitation link, at cold or warm launch, SHALL save it to an app-wide inbox before the account is known. The inbox SHALL accept one invitation at a time, only for the verified account and its shared store. A home SHALL be ready only when exactly one imported household with its list maps to the accepted share. Accepting SHALL NOT select the home; the user SHALL choose `Open` or `Not Now`. Receiving the same invitation again SHALL reuse its entry.

#### Scenario: Relaunch mid-join
- **WHEN** the app is killed while joining
- **THEN** the invitation shows `Couldn’t Join` with `Retry` after relaunch, and is not accepted again automatically

### Requirement: Invitation sheet for the recipient
The recipient's `Invitation` sheet SHALL show progress (`Joining <name>…`, `Loading <name>…`, `Opening <name>…`), `<name> is ready` with `Open`, or a problem with a way to retry, and SHALL close with `Not Now`. A ready invitation that was put off SHALL show a banner with `Open`.

#### Scenario: Ready
- **WHEN** the joined home has finished importing
- **THEN** the sheet shows `<name> is ready` with `Open`

#### Scenario: Link no longer valid
- **WHEN** iCloud cannot find the invitation
- **THEN** the sheet shows `Couldn’t Join` and its details say `iCloud could not find this invitation. Ask the owner for a new link.`

#### Scenario: Import problem
- **WHEN** the home was accepted but its groceries could not be loaded
- **THEN** the sheet shows `Couldn’t Load Home` with `Check Again`

### Requirement: No join while a leave is unfinished
Joining SHALL be refused while a leave of the same share zone is unresolved, and while private membership history is incomplete.

#### Scenario: Rejoin too soon
- **WHEN** a member whose leave is still being confirmed opens a new invitation to the same home
- **THEN** joining is refused with `Finish leaving this home before joining it again. Your personal cart and history are retained.`

#### Scenario: History still arriving
- **WHEN** private membership records referenced by the home have not arrived
- **THEN** joining is refused with `Saved membership information is still arriving. Check again before joining this home.`
