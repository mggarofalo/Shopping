## MODIFIED Requirements

### Requirement: One Home
A person SHALL belong to at most one Home in the app. While the device is in no Home, the app SHALL keep working on the list the device holds, and Settings SHALL offer to create a Home and to join one from an invitation link. Installing a build that can share SHALL NOT change a list already on the device and SHALL NOT send anything to iCloud until the shopper creates or joins a Home or the app finds the Home their iCloud account is already in. The app SHALL offer no Home switching.

#### Scenario: First launch
- **WHEN** I open the app for the first time with no invitation, and my iCloud account is in no Home
- **THEN** I see an empty list I can add to, and Settings offers `Create Home` and `Join with a link`

#### Scenario: Updating a phone that has a list
- **WHEN** my phone holds a list made before the app could share, my iCloud account is in no Home, and I install the build that can share and open it
- **THEN** my list, catalog, cart and Settings are as they were, and nothing has been sent to iCloud

## ADDED Requirements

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
