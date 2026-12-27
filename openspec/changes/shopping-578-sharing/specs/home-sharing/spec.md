## MODIFIED Requirements

### Requirement: One Home
A person SHALL belong to at most one Home in the app. While the phone is in no Home, the app SHALL keep working on the list the phone holds, and Settings SHALL offer to create a Home and to join one from an invitation link. Installing a build that can share SHALL NOT change a list already on the phone and SHALL NOT send anything to iCloud until the shopper creates or joins a Home. The app SHALL offer no Home switching.

#### Scenario: First launch
- **WHEN** I open the app for the first time with no invitation
- **THEN** I see an empty list I can add to, and Settings offers `Create Home` and `Join with a link`

#### Scenario: Updating a phone that has a list
- **WHEN** my phone holds a list made before the app could share, and I install the build that can and open it
- **THEN** my list, catalog, cart and Settings are as they were, and nothing has been sent to iCloud

### Requirement: Create a Home
Creating a Home SHALL need only the Home's name and the name the other members will see for the creator, and SHALL make the creator its owner. Once the Home exists the app SHALL show its list with the add field ready. A list the phone already held SHALL become the Home's list, with its catalog, stores, categories, people and my cart unchanged; with none, the list is empty.

#### Scenario: Create
- **WHEN** I create a Home named `Our house`, giving my name as `Sam`, on a phone with no list
- **THEN** I see an empty list, can add items at once, and Settings shows `Sam` as me and as the owner of `Our house`

#### Scenario: Create from the list on the phone
- **WHEN** my phone lists `Milk` and has `Eggs` in my cart, and I create a Home named `Our house`
- **THEN** `Milk` is on the Home's list and `Eggs` is in my cart, and a member who joins sees both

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
