## MODIFIED Requirements

### Requirement: Copy the local home to iCloud
`Home Settings` SHALL offer `Use iCloud` (identifier `shopping.home.useICloud`) with the footer `Copies this home to iCloud without In cart status. Your local home stays saved.` Tapping it SHALL capture and journal a copy, switch the app to account mode and keep the local home as the `On This iPhone` home. `Use iCloud` SHALL need a verified, not cached, iCloud account. The copy SHALL be applied once, into a new owned iCloud home with new UUIDs, when the account store opens.

#### Scenario: Copy keeps source
- **WHEN** the user taps `Use iCloud` on `My Home`
- **THEN** a new owned iCloud home named `My Home` opens, and the `On This iPhone` home, its cart flags and its clear history are unchanged

#### Scenario: What is copied
- **WHEN** the local home has stores, categories, people, archived and active catalog items, and active and archived groceries
- **THEN** the copy has the name, stores, categories, people and all catalog items, and only the unarchived groceries

#### Scenario: Progress
- **WHEN** the copy is running, or `Use iCloud` is switching the app to the account
- **THEN** `Home Settings` shows `Copying home…` (identifier `shopping.home.copyingToICloud`)

#### Scenario: Opening iCloud Homes
- **WHEN** `Open iCloud Homes` is switching the app to the account, which copies nothing
- **THEN** the same row reads `Opening iCloud Homes…`

#### Scenario: Copy refused
- **WHEN** the local home cannot be captured because it changed or its records are inconsistent
- **THEN** nothing is copied and `Home Settings` shows the written reason, such as `Home setup has changed. Check your homes before continuing.` or `This device’s home changed. Open it and try again.`

#### Scenario: Footer warns about cart status
- **WHEN** the user opens `Home Settings` for a device-only home that has not been copied
- **THEN** the footer under `Use iCloud` reads `Copies this home to iCloud without In cart status. Your local home stays saved.`
