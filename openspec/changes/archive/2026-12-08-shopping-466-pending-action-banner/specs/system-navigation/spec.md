## MODIFIED Requirements

### Requirement: Delivery waits for the user's screen
Delivery SHALL wait until the app is active, the home's tabs are shown and no sheet, alert or dialog is presented. It SHALL never dismiss the user's open screen. While a request is pending, a banner at the top of the screen SHALL read `Your requested action is waiting.` with `Cancel`, which SHALL drop the request.

#### Scenario: Editor open
- **WHEN** an editor sheet is open and the user picks the `Add item` quick action
- **THEN** the editor stays open and `Add to Groceries` opens only after it closes

#### Scenario: Cancel
- **WHEN** the user taps `Cancel` on the waiting banner
- **THEN** the request is dropped and the screen does not change

## REMOVED Requirements

### Requirement: Delivery only on the tabs
**Reason**: A pending request could not be seen or cancelled before a home opened (SHOPPING-466).
**Migration**: Replaced by `Pending requests are shown on every screen`.

## ADDED Requirements

### Requirement: Pending requests are shown on every screen
The waiting banner, its `Cancel` and the `Couldn’t open action` alert SHALL appear on every screen, including `Create a Home`, `Loading Homes…`, a home choice, an unavailable home and the store loading and failure screens. A request that expires there SHALL leave the banner.

#### Scenario: Waiting before a home opens
- **WHEN** the `Add item` quick action launches the app and it shows `Loading Homes…`
- **THEN** the banner `Your requested action is waiting.` appears with `Cancel`, and `Cancel` drops the request

#### Scenario: Failure before a home opens
- **WHEN** a quick action fails while the app shows `Create a Home`
- **THEN** the `Couldn’t open action` alert appears at once
