# siri-actions Specification

## Purpose

Covers the app's system entry points: App Shortcuts, Home Screen quick actions, adding items by voice (including the iOS 27 voice add), donations of in-app adds, bounded waits and privacy-preserving logs.

## Requirements

### Requirement: Advertised system entry points
The app SHALL advertise two App Shortcuts, `Add item` and `Search catalog`, and two Home Screen quick actions with the same names. Every App Shortcut phrase SHALL name the app by its spoken name, `Milk and Bananas`. `Open grocery list` SHALL remain callable for saved shortcuts but SHALL NOT be advertised. Every intent SHALL require local device authentication. Shortcut parameters SHALL be registered once per launch, not on catalog edits.

#### Scenario: Shortcuts app
- **WHEN** the user opens the app in the Shortcuts app
- **THEN** it lists `Add item` and `Search catalog`, and not `Open grocery list`

#### Scenario: Spoken phrase
- **WHEN** the user says `Add an item in Milk and Bananas`
- **THEN** the app's `Add item` action runs without the system app chooser

### Requirement: Navigation requests are bounded
Quick actions, `Open grocery list` and `Search catalog` SHALL queue one navigation request and write no data. Only one request SHALL be pending at a time. A request SHALL expire after 5 minutes. A request made while a home is open SHALL be dropped if the home changes before delivery.

#### Scenario: Second request
- **WHEN** a request is already pending and another arrives
- **THEN** the second fails with `Finish or cancel the pending action in Milk & Bananas first.`

### Requirement: Navigation waits for the user's screen
Delivery SHALL wait until the app is active, the home is open and no sheet or alert is presented, and SHALL never dismiss the user's open screen. While waiting, a banner SHALL read `Your requested action is waiting.` with `Cancel`. `Add item` SHALL return Groceries to its root and open `Add to Groceries` with no store or filter. `Search catalog` SHALL open Catalog with filters reset and the query in its search field.

#### Scenario: Sheet open
- **WHEN** an editor sheet is open and the user picks the `Add item` quick action
- **THEN** the waiting banner appears and Add to Groceries opens only after the editor closes

### Requirement: Add item matching
`Add item` SHALL ask `What would you like to add?` when no name or catalog item is given. It SHALL match the name against the current home's active remembered catalog after normalising case, diacritics, width and whitespace. Exact matches SHALL outrank substring matches, and results SHALL be sorted by name then UUID. One match SHALL be added. More than 20 matches SHALL fail with `Several catalog items match. Please try a more specific item name.`

#### Scenario: Several matches
- **WHEN** the catalog has `Whole milk` and `Oat milk` and the user asks to add `milk`
- **THEN** Siri asks `Which catalog item do you mean?`, showing each choice's category and purchase rules

#### Scenario: Exact match wins
- **WHEN** the catalog has `Milk` and `Oat milk` and the user asks to add `milk`
- **THEN** `Milk` is added without a question

### Requirement: Add item replies
A successful add SHALL reply `Added <name> to your grocery list.`, and an item already on the list SHALL reply `<name> is already on your grocery list.` When no catalog item matches exactly but a one-time grocery on the list has exactly that name, Siri SHALL report that grocery instead of offering a new item.

#### Scenario: Existing item
- **WHEN** the user asks to add `Bananas`, which is already on the list
- **THEN** Siri replies `Bananas is already on your grocery list.` and nothing changes

#### Scenario: One-time grocery
- **WHEN** a one-time `Birthday candles` is on the list and the user asks to add `birthday candles`
- **THEN** Siri replies `Birthday candles is already on your grocery list.`

### Requirement: Siri adds are captured and never edit existing groceries
Siri SHALL capture every candidate with its revision before asking anything, and the add SHALL add nothing if the chosen item changed, disappeared, was archived or became ineligible since. An existing grocery SHALL be reported, never renewed or edited, even when it is in a cart. A saved shortcut's catalog item SHALL resolve only in the home it was made in.

#### Scenario: Renamed during disambiguation
- **WHEN** an item is renamed while Siri is asking which item the user means
- **THEN** the add fails with `Your Home or account changed. Please start the action again.` and no grocery is created

#### Scenario: Name and saved item disagree
- **WHEN** a saved shortcut supplies the catalog item `Milk` and the name `Eggs`
- **THEN** it fails with `The item name and selected catalog item do not match. Choose one item and try again.`

### Requirement: Unknown names open the editor
An unknown name SHALL create nothing from Siri. Siri SHALL ask `No catalog match for <name>. Continue in Milk & Bananas to create it?` and then open the `New catalog item` editor in the app prefilled with the name; saving there is the user's choice.

#### Scenario: New item
- **WHEN** the user asks to add `Space pears`, which is not in the catalog, and continues
- **THEN** the app shows `New catalog item` with the name `Space pears`, and cancelling saves nothing

#### Scenario: Same name again while the editor is open
- **WHEN** the user asks Siri for `Space pears` again while that editor is still queued or open
- **THEN** Siri replies `That item is already open in Milk & Bananas. Save it there to add it to your list.`

### Requirement: Voice add on iOS 27
On iOS 27 builds, the app SHALL support the system create-reminder action as `Add grocery by voice`, accepting a free-form title and optionally its single grocery list, named `Grocery List`, which matches spoken names such as `grocery list`, `shopping list` and `groceries`. A list other than the home's list SHALL fail without changes. The app SHALL ask to continue in the foreground only when it is not already in front.

#### Scenario: Timed reminder
- **WHEN** the user asks Siri to remind them to buy milk at 5 pm in Milk & Bananas
- **THEN** Siri replies `Milk & Bananas only keeps your grocery list, so it can’t set timed or location reminders. Ask again and choose Reminders.` and adds nothing

#### Scenario: Extra details
- **WHEN** the voice request includes a note, flag, image, tag, URL or section
- **THEN** Siri replies `I can add a grocery name. Add notes or urgency in Milk & Bananas; attachments and tags aren’t supported.` and adds nothing

### Requirement: In-app adds are donated
Adds the user makes on the app's own screens SHALL be donated to iOS as voice-add actions carrying only the title and the home's list. Donation SHALL run in the background, best-effort, and SHALL never delay or fail the add. Edits, cart moves, Siri adds and adds made in an editor opened by Siri SHALL NOT be donated.

#### Scenario: Siri add not donated
- **WHEN** the user adds `Milk` through Siri
- **THEN** no donation is made for that add

### Requirement: Bounded waits with spoken failures
Siri actions SHALL wait at most 15 seconds for the home to open and at most 10 seconds for each store operation, and SHALL speak a specific failure for each case.

#### Scenario: Home still opening
- **WHEN** the home is not ready after 15 seconds
- **THEN** Siri replies `Your Home is still opening. Open Milk & Bananas and try again.`

#### Scenario: No home
- **WHEN** no home is available
- **THEN** Siri replies `Open Milk & Bananas and choose an available Home, then try again.`

#### Scenario: Busy store
- **WHEN** the store writer is blocked for 30 seconds during a Siri add
- **THEN** Siri replies after 10 seconds with `Milk & Bananas didn’t respond in time. Open the app to check your grocery list.`

#### Scenario: Other store error
- **WHEN** the add fails with any other store error
- **THEN** Siri replies `Milk & Bananas couldn’t update that item. Open the app to review your grocery list.`

### Requirement: Siri logs omit grocery text
Siri actions SHALL log start, outcome and failure under subsystem `com.mggarofalo.shopping`, category `Siri`, naming errors only by type, domain and code. Logs SHALL NOT contain grocery names.

#### Scenario: Failure log
- **WHEN** a Siri add of `Milk` fails
- **THEN** the log records the error's type, domain and code, and not `Milk`
