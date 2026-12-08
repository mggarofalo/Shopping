# system-navigation Specification

## Purpose

Covers requests from outside the app's screens that open a screen in the app: Home Screen quick actions, the `Open grocery list` and `Search catalog` actions, and the editor handoff from a Siri add. The `siri-actions` capability covers the add actions themselves.

## Requirements

### Requirement: Home Screen quick actions
The app icon's menu SHALL offer `Add item` (symbol `plus`) and `Search catalog` (symbol `magnifyingglass`). Each SHALL work whether it launches the app or the app is already running.

#### Scenario: Icon menu
- **WHEN** the user long-presses the Milk & Bananas icon
- **THEN** the menu offers `Add item` and `Search catalog`, and not `Open grocery list`

### Requirement: Navigation actions
`Open grocery list` and `Search catalog` SHALL open the app and queue a navigation request. `Search catalog` SHALL accept an optional `Search text`, and its Shortcuts summary SHALL read `Search catalog for <search text>`.

#### Scenario: Saved shortcut
- **WHEN** a saved shortcut runs `Search catalog` with `rice`
- **THEN** the app opens and searches Catalog for `rice`

### Requirement: One pending request
A navigation request SHALL write no data. At most one request SHALL be pending. A second request SHALL fail with `Finish or cancel the pending action in Milk & Bananas first.` A request SHALL expire after 5 minutes, and SHALL NOT survive an app relaunch.

#### Scenario: Second request from Shortcuts
- **WHEN** a request is pending and a shortcut runs `Search catalog`
- **THEN** the action fails with `Finish or cancel the pending action in Milk & Bananas first.` and the first request stays pending

#### Scenario: Expired request
- **WHEN** a request has waited more than 5 minutes
- **THEN** it is dropped and a new request is accepted

### Requirement: Requests stay with their home
A request made while a home is open SHALL be dropped if the app reopens its groceries, for example after a home or account change, before delivery. The app SHALL then show the alert `Couldn’t open action` with `Your Home or account changed. Please start the action again.` and `OK`. A request made while no home is open SHALL be delivered to the first home that opens before it expires.

#### Scenario: Home switched
- **WHEN** a request is waiting and the user switches home
- **THEN** nothing is opened and the `Couldn’t open action` alert appears

#### Scenario: Cold launch
- **WHEN** the `Add item` quick action launches the app
- **THEN** `Add to Groceries` opens once the home is ready

### Requirement: Delivery waits for the user's screen
Delivery SHALL wait until the app is active, the home's tabs are shown and no sheet, alert or dialog is presented. It SHALL never dismiss the user's open screen. While a request is pending, a banner at the top of the screen SHALL read `Your requested action is waiting.` with `Cancel`, which SHALL drop the request.

#### Scenario: Editor open
- **WHEN** an editor sheet is open and the user picks the `Add item` quick action
- **THEN** the editor stays open and `Add to Groceries` opens only after it closes

#### Scenario: Cancel
- **WHEN** the user taps `Cancel` on the waiting banner
- **THEN** the request is dropped and the screen does not change

### Requirement: Failed quick actions are shown
When a quick action cannot be queued, the app SHALL show the alert `Couldn’t open action` with the reason and `OK`.

#### Scenario: Quick action while one is pending
- **WHEN** a request is pending and the user picks a quick action
- **THEN** the alert reads `Finish or cancel the pending action in Milk & Bananas first.`

### Requirement: Add item opens an unfiltered Add sheet
The `Add item` quick action SHALL select Groceries, return it to its root, and open `Add to Groceries` with the catalog search active and no store, category, urgency or text filter, whatever filters Groceries has.

#### Scenario: From a subscreen
- **WHEN** the user left the app on `Recently cleared` and picks `Add item`
- **THEN** Groceries returns to its root and `Add to Groceries` opens with its `Search catalog` field

### Requirement: Open grocery list shows the list root
`Open grocery list` SHALL select Groceries and return it to its root, and open nothing else.

#### Scenario: From Settings
- **WHEN** a saved shortcut runs `Open grocery list` while Settings is selected
- **THEN** the app shows the Groceries root

### Requirement: Search catalog opens Catalog
A catalog request SHALL select Catalog, end any selection, reset its filters, put the search text in its search field and present search. The quick action SHALL use empty search text.

#### Scenario: Filtered Catalog
- **WHEN** Catalog has a store filter and the user picks `Search catalog`
- **THEN** Catalog shows no filters and an empty, active search field

### Requirement: Unknown-name handoff opens the new item editor
A queued unknown name SHALL select Groceries, return it to its root, open `Add to Groceries` searching for that name, and open `New catalog item` on top. The editor's name (`shopping.catalog.name`) SHALL be the requested name, with its first letter capitalised where that does not change how it matches. The new item SHALL start with `Any store` and no category.

#### Scenario: Prefilled editor
- **WHEN** the handoff for `space pears` is delivered
- **THEN** `New catalog item` shows `Space pears`

### Requirement: Closing the handoff editor
`Cancel` in the handoff's `New catalog item` SHALL return to `Add to Groceries` and save nothing. `Save and Add to List` (`shopping.catalog.saveAndAddToList`) SHALL save the item, add it to the list and return to Groceries.

#### Scenario: Cancel
- **WHEN** the user taps `Cancel`
- **THEN** `Add to Groceries` remains, and no catalog item or grocery exists

#### Scenario: Save
- **WHEN** the user taps `Save and Add to List`
- **THEN** `Space pears` is in the catalog and on the grocery list, including after relaunch

### Requirement: Pending requests are shown on every screen
The waiting banner, its `Cancel` and the `Couldn’t open action` alert SHALL appear on every screen, including `Create a Home`, `Loading Homes…`, a home choice, an unavailable home and the store loading and failure screens. A request that expires there SHALL leave the banner.

#### Scenario: Waiting before a home opens
- **WHEN** the `Add item` quick action launches the app and it shows `Loading Homes…`
- **THEN** the banner `Your requested action is waiting.` appears with `Cancel`, and `Cancel` drops the request

#### Scenario: Failure before a home opens
- **WHEN** a quick action fails while the app shows `Create a Home`
- **THEN** the `Couldn’t open action` alert appears at once
