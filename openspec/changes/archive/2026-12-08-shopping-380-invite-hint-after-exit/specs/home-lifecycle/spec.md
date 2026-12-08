## MODIFIED Requirements

### Requirement: Empty entry screen
When discovery is complete and finds no homes, the entry screen SHALL offer `Create Home` (identifier `shopping.home.createFirst`). It SHALL always show `Invited? Open your invite link.` Its title SHALL depend on whether this device has ever recorded a home deletion or leave.

#### Scenario: No homes yet
- **WHEN** no home deletion or leave was ever recorded
- **THEN** the screen shows `Create a Home`, `Invited? Open your invite link.` and `Create Home`

#### Scenario: After a deletion or leave
- **WHEN** a home deletion or leave was ever recorded, even long ago
- **THEN** the screen shows `No Homes`, `Invited? Open your invite link.` and `Create Home`

#### Scenario: Homes button on the empty screen
- **WHEN** the empty screen shows and any invitation entry is listed, any home deletion is unfinished, or reading deletion status failed
- **THEN** it also shows `Homes` (identifier `shopping.home.choose`)

#### Scenario: Create the first home fails
- **WHEN** the user taps `Create Home` and creation fails
- **THEN** the screen shows `Couldn’t create home. Try again.` in red
