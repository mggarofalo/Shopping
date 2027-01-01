# home-sharing Specification

## Purpose

Covers the Home and who is in it: creating the one Home, inviting someone by a link, joining, the member list, leaving and removing. Whether a joiner is matched to their invitation automatically or picks their name is settled by the spike in `docs/design.md`; the requirements below hold either way.

## Requirements

### Requirement: One Home
A person SHALL belong to at most one Home in the app. While the device is in no Home, the app SHALL keep working on the list the device holds, and Settings SHALL offer to create a Home and to join one from an invitation link. Installing a build that can share SHALL NOT change a list already on the device and SHALL NOT send anything to iCloud until the shopper creates or joins a Home or the app finds the Home their iCloud account is already in. The app SHALL offer no Home switching.

#### Scenario: First launch
- **WHEN** I open the app for the first time with no invitation, and my iCloud account is in no Home
- **THEN** I see an empty list I can add to, and Settings offers `Create Home` and `Join with a link`

#### Scenario: Updating a phone that has a list
- **WHEN** my phone holds a list made before the app could share, my iCloud account is in no Home, and I install the build that can share and open it
- **THEN** my list, catalog, cart and Settings are as they were, and nothing has been sent to iCloud

### Requirement: Create a Home
Creating a Home SHALL need only the Home's name and the name the other members will see for the creator, and SHALL make the creator its owner. Once the Home exists the app SHALL show its list with the add field ready. A list the phone already held SHALL become the Home's list, with its catalog, stores, categories, people and my cart unchanged; with none, the list is empty.

#### Scenario: Create
- **WHEN** I create a Home named `Our house`, giving my name as `Sam`, on a phone with no list
- **THEN** I see an empty list, can add items at once, and Settings shows `Sam` as me and as the owner of `Our house`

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
Opening an invitation link on a phone with the app installed SHALL bring the person into the Home and show its list. Settings SHALL also join from an invitation link on the clipboard, for when opening the link does not open the app. The joiner SHALL become the invited name: automatically, or by choosing from the names still not joined under the question `Which one are you?`. The question SHALL be asked at the top of the list, without a sheet or an alert, and SHALL stay until answered.

#### Scenario: Join
- **WHEN** Alex opens the link on their iPhone
- **THEN** Alex sees the Home's list, and my member list shows `Alex` as joined

#### Scenario: Join from a copied link
- **WHEN** Alex copies the link and taps `Paste` beside `Join with a link` in Settings
- **THEN** Alex is brought into the Home as when opening the link

#### Scenario: The app cannot tell who joined
- **WHEN** `Alex` and `Robin` are both invited and not yet joined, and the app cannot tell which of them opened the link
- **THEN** the list shows `Which one are you?` with `Alex` and `Robin`, and choosing `Alex` makes the joiner `Alex`

### Requirement: Member list
The app SHALL list the Home's members by the names typed for them, marking the owner, which one is me, and who has not yet joined. Those names SHALL be the names shown in cart markings and notices.

#### Scenario: Names in use
- **WHEN** the member invited as `Alex` carts `Milk`
- **THEN** my list marks `Milk` as in Alex's cart

### Requirement: Cancel an invitation
The owner SHALL be able to cancel a pending invitation from the member list with one action, without confirming. A cancelled invitation's link SHALL NOT admit anyone.

#### Scenario: Cancelled link
- **WHEN** I cancel the invitation for `Alex` and Alex then opens the link
- **THEN** Alex is not brought into the Home and is told the invitation is no longer valid

#### Scenario: No confirmation
- **WHEN** I cancel the invitation for `Alex`
- **THEN** `Alex` leaves the member list and nothing is presented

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
When a person joins from a phone that holds a list of its own, its items, stores, categories and people SHALL be added to the Home. An item or store with the same name as one in the Home, ignoring case and surrounding spaces, SHALL become that one; such an item SHALL keep the Home's category and gain the stores of both. An item only the joiner had SHALL keep its category. The joiner's listed items and cart SHALL stay listed and carted. Joining SHALL delete nothing.

#### Scenario: A joiner with a list
- **WHEN** Robin's phone lists `Milk` and has `Tea` in the cart, the Home lists `Milk`, and Robin joins
- **THEN** the Home has one `Milk`, on the list, and `Tea`, in Robin's cart, on every member's phone

#### Scenario: Stores are merged and the joiner's category is dropped
- **WHEN** Robin's phone has `Milk` in category `Fridge` at `Aldi` and `Costco`, the Home has `Milk` in `Dairy` at `Costco` and `Whole Foods`, and Robin joins
- **THEN** the Home has one `Milk`, in `Dairy`, at `Costco`, `Whole Foods` and `Aldi`, and one store named `Costco`

#### Scenario: An item only the joiner had
- **WHEN** Robin's phone has `Tea` in category `Fridge` at `Aldi`, the Home has no `Tea`, and Robin joins
- **THEN** the Home has `Tea`, in `Fridge`, at `Aldi`

#### Scenario: The Home's copy has no category
- **WHEN** Robin's phone has `Rice` in category `Pantry`, the Home has `Rice` with no category, and Robin joins
- **THEN** the Home has one `Rice`, with no category

### Requirement: A joiner's categories are added, and the joiner is told
A joiner's category with the same name as one in the Home, ignoring case and surrounding spaces, SHALL become that one. A category the Home lacked SHALL be added after the Home's own. The joiner's list SHALL then name the categories that were added, in one notice at its top that stays until dismissed. When none was added there SHALL be no notice.

#### Scenario: A category both sides have
- **WHEN** Robin's phone has `Butter` in category `dairy`, the Home has a category `Dairy` and no `Butter`, and Robin joins
- **THEN** the Home has one category `Dairy`, with `Butter` in it

#### Scenario: New categories are added, with a notice
- **WHEN** Robin's phone has categories `Bakery` and `Pets`, the Home has `Produce` and `Dairy`, and Robin joins
- **THEN** the Home's categories are `Produce`, `Dairy`, `Bakery`, `Pets` in that order, and Robin's list shows `Added categories: Bakery, Pets` until Robin dismisses it

#### Scenario: No new category
- **WHEN** Robin's phone has no category the Home lacks, and Robin joins
- **THEN** Robin's list shows no notice about categories

### Requirement: Creating never makes a second Home
Creating a Home on a device whose iCloud account already owns or has joined one SHALL NOT make another. The device SHALL be brought into the Home the account is in, as when the app finds it.

#### Scenario: Create on a second device
- **WHEN** I own `Our house`, where I am `Sam`, and on my iPad I create a Home named `Mine`, giving my name as `Sammy`
- **THEN** the iPad shows the list of `Our house`, Settings shows `Sam` as me and as its owner, and there is no Home named `Mine`

### Requirement: A device finds the Home my account is in
While the device is in no Home, the app SHALL look, at each launch and at each return to the foreground, for the Home my iCloud account owns or has joined, and SHALL bring the device into it with nothing for me to do. I SHALL be the member my account already is, without being asked which one I am.

#### Scenario: A second device
- **WHEN** I own `Our house`, which lists `Milk`, and I open the app for the first time on my iPad, signed in to the same iCloud account
- **THEN** the iPad shows `Milk` on the list of `Our house` without my doing anything, and Settings shows me as its owner

#### Scenario: A member's second device
- **WHEN** I joined Sam's Home as `Alex` on my iPhone, and I open the app for the first time on my iPad
- **THEN** the iPad shows the list of Sam's Home, I am `Alex`, and I am not asked which one I am

#### Scenario: Found on return
- **WHEN** my iPad was offline when I first opened the app, and I return to the app once it is online
- **THEN** the iPad shows the list of `Our house`

### Requirement: Finding keeps what the device held
What the device held when the app finds my Home SHALL be added to the Home as a joiner's is, under `Joining keeps what the phone held` and `A joiner's categories are added, and the joiner is told`. Finding SHALL delete nothing.

#### Scenario: The device had a list
- **WHEN** my iPad has `Tea` in a category `Pantry` that `Our house` lacks, and the app finds `Our house`
- **THEN** `Tea` is in `Our house` on every device, `Pantry` is after its other categories, and the iPad's list shows `Added categories: Pantry` until I dismiss it

### Requirement: Looking for my Home is silent
Looking SHALL NOT hold up the list the device already has or the add field, and SHALL present nothing. When iCloud is signed out or out of reach, or my account is in no Home, the app SHALL say nothing and SHALL leave the device's list as it was.

#### Scenario: Nothing to find
- **WHEN** I open the app in no Home while iCloud is signed out or out of reach, or while my account is in no Home
- **THEN** I see the list the device holds, with no alert and no message, and Settings still offers `Create Home` and `Join with a link`
