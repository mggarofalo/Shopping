# app-shell Specification

## Purpose

Covers the iPhone app's frame: the app's name and orientations, the three tabs, the Settings screen and its sections, the appearance preference and accent colour, the app version display, the Siri and Shortcuts section, haptics and the toast feedback screens share.

## Requirements

### Requirement: App identity and device support
The app SHALL appear on the Home Screen as `Milk & Bananas` and use the spoken name `Milk and Bananas`, declared as both `CFBundleSpokenName` and `INAlternativeAppNames`. Siri phrases that use this name are in siri-actions. It SHALL run on iPhone with iOS 17 or later, in portrait, landscape left and landscape right.

#### Scenario: Rotation
- **WHEN** the user turns the iPhone to landscape
- **THEN** the app rotates

### Requirement: Silent update delivery
At launch the app SHALL register for remote notifications so iCloud can deliver changes in the background, and SHALL NOT ask for permission to show alerts.

#### Scenario: First launch
- **WHEN** the user opens the app for the first time
- **THEN** no notification permission prompt appears

### Requirement: Three-tab layout
Once a home is open, the iPhone app SHALL show a tab view with three tabs in this order: `Groceries` (symbol `list.bullet`), `Catalog` (symbol `books.vertical`) and `Settings` (symbol `gearshape`). `Groceries` SHALL be selected at launch. The selected tab SHALL NOT be restored after relaunch.

#### Scenario: Tabs after launch
- **WHEN** the app finishes loading a home
- **THEN** the tab bar shows Groceries, Catalog and Settings, with Groceries selected

### Requirement: Opening a home starts the tabs fresh
When the app opens a different home, or reopens the current one after closing it, it SHALL rebuild the tabs. `Groceries` SHALL be selected, pushed screens and sheets inside the tabs SHALL be gone, and toasts, including pending `Undo` actions, SHALL be dismissed.

#### Scenario: Switch home from Settings
- **WHEN** the user switches to another home from Settings
- **THEN** the app shows the Groceries tab of that home with no toast

### Requirement: Accent colour
The app SHALL tint the tabs and the screens shown before them with the grocery accent colour: sRGB 0.10, 0.32, 0.23 in light appearance and 0.35, 0.72, 0.55 in dark appearance. With Increase Contrast on, the accent SHALL be 0.05, 0.22, 0.15 in light and 0.55, 0.88, 0.70 in dark, and the secondary text and urgent colours SHALL also move further from the background.

#### Scenario: Dark appearance
- **WHEN** the app draws in dark appearance
- **THEN** tinted controls use the lighter green

#### Scenario: Increase Contrast
- **WHEN** Increase Contrast is on
- **THEN** the accent, secondary text and urgent colours each have more contrast against the background than without it

### Requirement: Settings screen sections
The Settings tab SHALL show an inline-titled `Settings` list with these sections, top to bottom:
1. The home picker (see `home-lifecycle`).
2. A section titled with the current home's display name, or `Home settings` when no home name is available, holding navigation links `Stores`, `Categories` and `People` (see `household-metadata`).
3. `Appearance`.
4. `Siri & Shortcuts`.
5. `About`, holding `App Version`.

#### Scenario: Management links
- **WHEN** the current home is named `Garofalo Home` and the user opens Settings
- **THEN** a section titled `Garofalo Home` lists Stores, Categories and People, each opening its management screen

### Requirement: Appearance preference
Settings SHALL offer a `Color scheme` picker (identifier `shopping.appearance`) with `System`, `Light` and `Dark`. The choice SHALL apply to the whole app, be stored on the device under the key `shopping.appearance`, and NOT sync with the household. It SHALL default to `System`, which follows the device; an unrecognised stored value SHALL behave as `System`. The picker SHALL be segmented at standard text sizes and a menu at accessibility sizes.

#### Scenario: Choice survives relaunch
- **WHEN** the user selects `Dark`, quits the app and launches it again
- **THEN** Settings shows `Dark` selected and the app draws in dark appearance

#### Scenario: Default
- **WHEN** the app runs for the first time on a device
- **THEN** the picker shows `System` and the app follows the device appearance

### Requirement: App version display
The About section SHALL show `App Version` (value identifier `shopping.settings.version`) as `<marketing version> (<first 8 characters of the build commit>)`, with `-dirty` appended when the build came from an uncommitted tree.

#### Scenario: Release build
- **WHEN** the marketing version is `1.6.2` and the build commit is `8e43997a1b2c3d4e5f60718293a4b5c6d7e8f901`
- **THEN** App Version reads `1.6.2 (8e43997a)`

### Requirement: Unknown version parts
The app SHALL accept a build commit only when it is a 40-character lowercase hexadecimal SHA, optionally followed by `-dirty`, ignoring surrounding whitespace. Without a valid commit the value SHALL be `<marketing version> (Unknown commit)`; without a marketing version, the short commit alone; with neither, `Unknown`.

#### Scenario: Malformed commit file
- **WHEN** the marketing version is `1.6.2` and the bundled commit text is `main`
- **THEN** App Version reads `1.6.2 (Unknown commit)`

### Requirement: Siri and Shortcuts section
Settings SHALL show a `Siri & Shortcuts` section with the system Shortcuts link for the app (identifier `shopping.siri.shortcuts`). On iOS versions before 27 its footer SHALL read `Say “Add an item in Milk and Bananas,” then say its name. New items open in the app for you to review and save.` On iOS 27 and later the footer SHALL start with `With Siri AI, try “Add milk to Milk and Bananas.” If Siri chooses another app, use the prompted action. ` followed by the same two sentences.

#### Scenario: iOS 26 device
- **WHEN** the user opens Settings on iOS 26
- **THEN** the footer reads `Say “Add an item in Milk and Bananas,” then say its name. New items open in the app for you to review and save.`

### Requirement: Haptic events
The app SHALL use three haptic events for command feedback: a light impact for small changes, a success notification for completed work and a warning notification for removals, deletions and a refused category undo. Each screen's spec says when it plays them; screens whose spec names no haptic play none, and so do the Watch and Siri.

#### Scenario: Removal
- **WHEN** a command that plays the warning event completes
- **THEN** the device plays the system warning notification haptic

### Requirement: Transient feedback toasts
Command feedback that does not need an answer SHALL appear as toasts floating at the bottom of the screen. A success toast SHALL dismiss itself after 3 seconds and a notice or failure toast after 5 seconds. A toast with an action SHALL stay for 10 seconds. While its action runs, the toast SHALL stay however long the action takes; if the action returns without closing the toast, a fresh 10-second window SHALL start.

#### Scenario: Dismissing a toast
- **WHEN** the user taps a toast card, swipes it down or sideways, or uses the VoiceOver `Dismiss` action
- **THEN** the toast disappears

#### Scenario: Undo window
- **WHEN** a command shows a toast with an `Undo` action
- **THEN** the toast stays on screen for 10 seconds unless the user dismisses it or the action succeeds

#### Scenario: Undo still running at the end of the window
- **WHEN** the user taps `Undo` 8 seconds after the toast appeared and the restore takes 5 seconds
- **THEN** the toast stays until the restore returns

#### Scenario: Undo that fails late
- **WHEN** the user taps `Undo` and the restore throws after the toast's first 10 seconds
- **THEN** the toast stays for another 10 seconds so `Undo` can be tried again, then disappears

#### Scenario: Failure toast
- **WHEN** a command fails and shows a failure toast without an action
- **THEN** the toast disappears after 5 seconds

### Requirement: Toast appearance
Success, notice and failure toasts SHALL show a green checkmark, an accent-coloured information symbol and an orange warning triangle. Several toasts SHALL stack, newest at the bottom. The toast area SHALL have the identifier `shopping.toast.host` and each message `shopping.feedback.message`.

#### Scenario: Two results
- **WHEN** a second toast arrives while one is visible and they do not coalesce
- **THEN** both show, the newer one below

### Requirement: Toast actions
Tapping a toast's action SHALL run it and dismiss the toast only when the action accepts the request. An action that cannot run for the current home SHALL leave the toast in place. A screen's own spec MAY close the toast after another refusal, such as a category undo refused for a newer change.

#### Scenario: Action accepted
- **WHEN** the user taps `Undo` and the app accepts it
- **THEN** the toast is dismissed

#### Scenario: Action refused
- **WHEN** the user taps `Undo` and the app cannot act on it for the current home
- **THEN** the toast stays

### Requirement: Toast accessibility
The toast system SHALL post each new or changed message once as an accessibility announcement. With Reduce Motion on, toasts SHALL appear and disappear without animation.

#### Scenario: Coalesced message
- **WHEN** a toast's counted summary replaces its earlier message
- **THEN** the new summary is announced

### Requirement: Toast coalescing
An actionless toast that has the same coalescing key as the newest toast SHALL replace it with a counted summary and restart its dismissal timer. Toasts with an action SHALL never coalesce.

#### Scenario: Several cart adds
- **WHEN** three actionless toasts with the same coalescing key appear in quick succession
- **THEN** one counted toast remains, such as grocery-list's `3 items moved to In cart.`

### Requirement: Toasts stay clear of bottom bars
A screen with its own bottom toolbar or bottom bar SHALL show toasts above that bar, and the app-wide toast area SHALL yield to it while that screen is visible. Other screens SHALL show toasts above the tab bar. Only the toast card SHALL take touches.

#### Scenario: Checkout stays reachable
- **WHEN** a toast is visible on My cart
- **THEN** the toast sits above the `Check out` button, and the button can still be tapped

### Requirement: Accent fill colour
Swipe actions and prominent buttons that put white symbols or text on the accent SHALL fill with the accent fill colour. It SHALL match the accent colour except in dark appearance with Increase Contrast, where it SHALL be sRGB 0.10, 0.45, 0.32, so turning on Increase Contrast raises the contrast of white on the fill in both appearances.

#### Scenario: Dark Increase Contrast swipe action
- **WHEN** Increase Contrast is on in dark appearance and the user swipes a grocery row
- **THEN** the white `Add to cart` symbol has more contrast against its green fill than without Increase Contrast
