# home-sharing Specification

## Purpose

Covers the Home and who is in it: creating the one Home, inviting someone by a link, joining, the member list, leaving and removing. Whether a joiner is matched to their invitation automatically or picks their name is settled by the spike in `docs/design.md`; the requirements below hold either way.

## Requirements

### Requirement: One Home
A person SHALL belong to at most one Home in the app. With no Home, the app SHALL offer to create one or to join one from an invitation link, and SHALL offer no list. The app SHALL offer no Home switching and no Home that lives on one device only.

#### Scenario: First launch
- **WHEN** I open the app for the first time, signed in to iCloud, with no invitation
- **THEN** I am offered `Create Home` and told how to join with a link

### Requirement: Create a Home
Creating a Home SHALL need only a name and SHALL make the creator its owner. Once the Home exists the app SHALL show its list with the add field ready. A list the phone already held SHALL become the Home's list, with its catalog, stores, categories, people and my cart unchanged; with none, the list is empty.

#### Scenario: Create
- **WHEN** I create a Home named `Our house` on a phone with no list
- **THEN** I see an empty list, can add items at once, and Settings shows me as the owner of `Our house`

#### Scenario: Create from the list on the phone
- **WHEN** my phone lists `Milk` and has `Eggs` in my cart, and I create a Home named `Our house`
- **THEN** `Milk` is on the Home's list and `Eggs` is in my cart, and a member who joins sees both

### Requirement: Invite by name and link
The owner SHALL invite someone by typing that person's name. The app SHALL then present the system share sheet with an invitation link, and the member list SHALL show the typed name as not yet joined. The app SHALL offer inviting to the owner only.

#### Scenario: Invite Alex
- **WHEN** I, the owner, type `Alex` and send the link by Messages
- **THEN** the member list shows `Alex` as invited and not yet joined

#### Scenario: A member who is not the owner
- **WHEN** Alex, who joined my Home, opens the member list
- **THEN** Alex is offered no way to invite

### Requirement: Join from a link
Opening an invitation link on a phone with the app installed SHALL bring the person into the Home and show its list. The joiner SHALL become the invited name: automatically, or by choosing from the names still not joined under the question `Which one are you?`.

#### Scenario: Join
- **WHEN** Alex opens the link on their iPhone
- **THEN** Alex sees the Home's list, and my member list shows `Alex` as joined

### Requirement: Member list
The app SHALL list the Home's members by the names typed for them, marking the owner, which one is me, and who has not yet joined. Those names SHALL be the names shown in cart markings and notices.

#### Scenario: Names in use
- **WHEN** the member invited as `Alex` carts `Milk`
- **THEN** my list marks `Milk` as in Alex's cart

### Requirement: Cancel an invitation
A pending invitation SHALL be cancellable from the member list. A cancelled invitation's link SHALL NOT admit anyone.

#### Scenario: Cancelled link
- **WHEN** I cancel the invitation for `Alex` and Alex then opens the link
- **THEN** Alex is not brought into the Home and is told the invitation is no longer valid

### Requirement: Leave
A member who is not the owner SHALL be able to leave the Home after confirming. After leaving, that person's app SHALL show the no-Home state, their cart SHALL be gone, and the Home's list SHALL be unchanged for the others.

#### Scenario: Alex leaves
- **WHEN** Alex leaves
- **THEN** Alex's app offers to create or join a Home, and my list still holds every item

### Requirement: Remove a member
The owner SHALL be able to remove a member after confirming. A removed member SHALL lose access to the Home's list on all their devices. The app SHALL offer no action that deletes the Home.

#### Scenario: Removed
- **WHEN** I, the owner, remove Alex
- **THEN** Alex's app stops showing the Home's list once it next syncs, and Alex no longer appears in my member list

### Requirement: Failures can be retried
When creating, inviting, joining, leaving or removing fails, the app SHALL say what failed in plain words and leave the shopper able to try the same action again. A failure SHALL NOT leave the app unable to show a Home it already had.

#### Scenario: Invite fails offline
- **WHEN** I try to invite `Alex` with no connection
- **THEN** I am told the invitation could not be made, and inviting `Alex` again once online works

### Requirement: Joining keeps what the phone held
When a person joins a Home from a phone that already holds a list of its own, the items, stores, categories and people on that phone SHALL be added to the Home, and an item with the same name as one in the Home, ignoring case and surrounding spaces, SHALL become that item. What was in the joiner's cart SHALL be in their cart in the Home. Joining SHALL NOT delete anything from the phone or from the Home.

#### Scenario: A joiner with a list
- **WHEN** Robin's phone lists `Milk` and has `Tea` in the cart, the Home lists `Milk`, and Robin joins
- **THEN** the Home has one `Milk`, on the list, and `Tea`, in Robin's cart, on every member's phone
