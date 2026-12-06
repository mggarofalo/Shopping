# app-shell Specification

## Purpose

Covers the iPhone app's frame: the three tabs, the Settings screen and its sections, the appearance preference, the app version display, the Siri and Shortcuts section, and the toast feedback every screen uses.

## Requirements

### Requirement: Three-tab layout
Once a home is ready, the iPhone app SHALL show a tab view with three tabs in this order: `Groceries` (symbol `list.bullet`), `Catalog` (symbol `books.vertical`) and `Settings` (symbol `gearshape`). The app SHALL apply the grocery accent colour as the tint for every tab, and for the onboarding, home and recovery screens shown before the tabs.

#### Scenario: Tabs after launch
- **WHEN** the app finishes loading a home
- **THEN** the tab bar shows Groceries, Catalog and Settings, with Groceries first

### Requirement: Settings screen sections
The Settings tab SHALL show an inline-titled `Settings` list with these sections, top to bottom:
1. The home picker (see `home-lifecycle`).
2. A section titled with the current home's display name, or `Home settings` when no home name is available, holding navigation links `Stores`, `Categories` and `People`.
3. `Appearance`.
4. `Siri & Shortcuts`.
5. `About`, holding `App Version`.

#### Scenario: Management links
- **WHEN** the current home is named `Garofalo Home` and the user opens Settings
- **THEN** a section titled `Garofalo Home` lists Stores, Categories and People, each opening its management screen

### Requirement: Appearance preference
Settings SHALL offer a `Color scheme` picker with the choices `System`, `Light` and `Dark`. The choice SHALL apply to the whole app, SHALL be stored on the device under the key `shopping.appearance`, and SHALL default to `System`. `System` SHALL follow the device appearance. An unrecognised stored value SHALL behave as `System`. The preference SHALL NOT sync with the household. The picker SHALL be segmented at standard text sizes and a menu at accessibility text sizes.

#### Scenario: Choice survives relaunch
- **WHEN** the user selects `Dark`, quits the app and launches it again
- **THEN** Settings shows `Dark` selected and the app draws in dark appearance

#### Scenario: Default
- **WHEN** the app runs for the first time on a device
- **THEN** the picker shows `System` and the app follows the device appearance

### Requirement: App version display
The About section SHALL show `App Version` as `<marketing version> (<first 8 characters of the build commit>)`, with `-dirty` appended to the commit when the build came from an uncommitted tree. The app SHALL accept a build commit only when it is a 40-character lowercase hexadecimal SHA, optionally followed by `-dirty`. Without a valid commit, the value SHALL be `<marketing version> (Unknown commit)`. Without a marketing version, it SHALL be the commit alone. With neither, it SHALL be `Unknown`.

#### Scenario: Release build
- **WHEN** the marketing version is `1.6.2` and the build commit is `8e43997a1b2c3d4e5f60718293a4b5c6d7e8f901`
- **THEN** App Version reads `1.6.2 (8e43997a)`

#### Scenario: Malformed commit file
- **WHEN** the marketing version is `1.6.2` and the bundled commit text is `main`
- **THEN** App Version reads `1.6.2 (Unknown commit)`

### Requirement: Siri and Shortcuts section
Settings SHALL show a `Siri & Shortcuts` section with the system Shortcuts link for the app. On iOS versions before 27 its footer SHALL read `Say “Add an item in Milk and Bananas,” then say its name. New items open in the app for you to review and save.` On iOS 27 and later the footer SHALL start with `With Siri AI, try “Add milk to Milk and Bananas.” If Siri chooses another app, use the prompted action. ` followed by the same sentence.

#### Scenario: iOS 26 device
- **WHEN** the user opens Settings on iOS 26
- **THEN** the footer reads `Say “Add an item in Milk and Bananas,” then say its name. New items open in the app for you to review and save.`

### Requirement: Transient feedback toasts
The app SHALL report the result of user commands with toasts that float at the bottom of the screen, each with a severity of success, notice or failure. A success toast SHALL dismiss itself after 3 seconds and a notice or failure toast after 5 seconds. A toast with an action, such as `Undo`, SHALL stay for at least 10 seconds. Every new or changed toast message SHALL be posted once as an accessibility announcement.

#### Scenario: Dismissing a toast
- **WHEN** the user taps a toast card, swipes it down or sideways, or uses the VoiceOver Dismiss action
- **THEN** the toast disappears

#### Scenario: Toast action
- **WHEN** the user taps a toast's `Undo` and the undo succeeds
- **THEN** the toast is dismissed

#### Scenario: Undo window
- **WHEN** a command shows a success toast with an `Undo` action
- **THEN** the toast stays on screen for 10 seconds unless the user dismisses it or taps Undo

#### Scenario: Failure toast
- **WHEN** a command fails and shows a failure toast without an action
- **THEN** the toast disappears after 5 seconds

### Requirement: Toast coalescing
Consecutive actionless toasts that share a coalescing key SHALL replace the newest toast with a counted summary and restart its dismissal timer. Toasts with an action SHALL never coalesce.

#### Scenario: Several cart adds
- **WHEN** the user moves three groceries to the cart in quick succession
- **THEN** one toast remains, reading `3 items moved to In cart.`

### Requirement: Toasts stay clear of bottom bars
A screen with a bottom toolbar or a bottom safe-area bar SHALL host its own toasts above that bar, and the app-wide toast host SHALL yield to it while that screen is visible. Other screens SHALL show toasts above the tab bar. Only the toast card SHALL take touches.

#### Scenario: Checkout stays reachable
- **WHEN** a toast is visible on My cart
- **THEN** the toast sits above the `Check out` button, and the button can still be tapped
