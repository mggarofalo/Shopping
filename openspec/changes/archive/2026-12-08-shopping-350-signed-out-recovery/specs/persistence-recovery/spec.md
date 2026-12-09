## MODIFIED Requirements

### Requirement: Account stores open only for the verified account
Opening account mode SHALL read the current iCloud account and SHALL fail with `Your iCloud account changed. Reconnect before opening a personal cart.` if the account changes before the stores are shown. A saved account binding SHALL let the stores open while the account check cannot reach iCloud. With no usable account, opening SHALL fail into the account failure screen, and the saved launch mode SHALL stay `account` until the user opens the device-local home.

#### Scenario: Offline launch with a saved account
- **WHEN** the device is offline at launch in account mode and the account binding was saved earlier
- **THEN** the account stores open with the saved account

#### Scenario: Signed out of iCloud
- **WHEN** the device is in account mode and the user has signed out of iCloud
- **THEN** the app shows `iCloud account unavailable` with `Sign in to iCloud in iPhone Settings, then try again. Your saved data was left unchanged.`

### Requirement: Account changes keep data separate
When the iCloud account changes, signs out or becomes restricted, the app SHALL retire automatic invitation opening bound to the old account and drop any local-home copy preparation or copy selection made for it. In account mode it SHALL reopen stores for the current account through a store transition, or, if no account can be read, retire the stores into the account failure screen. Another account SHALL never reuse the old account's home selection, creation, conversion or replacement records.

#### Scenario: Different account signs in
- **WHEN** another iCloud account becomes current while account stores are open
- **THEN** the app shows `Opening groceries…` and opens that account's stores, without the previous account's selected home

#### Scenario: Signed out while open
- **WHEN** the user signs out of iCloud while account stores are open
- **THEN** the stores are retired and `iCloud account unavailable` appears

## ADDED Requirements

### Requirement: Account failure screen
When opening or keeping account mode fails because the iCloud account is signed out, restricted, unavailable or changed, the app SHALL show `iCloud account unavailable` with account guidance (identifier `shopping.persistence.description`), `Technical details` and `Retry`. A signed-out account SHALL read `Sign in to iCloud in iPhone Settings, then try again. Your saved data was left unchanged.`

#### Scenario: Restricted account
- **WHEN** opening account mode fails because the account is restricted
- **THEN** the app shows `iCloud account unavailable` with `This iPhone can’t use its iCloud account. Your saved data was left unchanged.`

### Requirement: Account failure opens the device-local home
When the account failure screen is shown and this device keeps a device-local home, the screen SHALL offer `Open <home name>` (identifier `shopping.persistence.openDeviceHome`). It SHALL open that home without any account and save it as the launch route, so a relaunch opens it.

#### Scenario: Signed out with a kept home
- **WHEN** the user signed out of iCloud, kept `Original home` on this iPhone and taps `Open Original home`
- **THEN** `Original home` opens without a personal cart, and a relaunch opens it again
