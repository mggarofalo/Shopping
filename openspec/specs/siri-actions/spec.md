# siri-actions Specification

## Purpose

Covers adding groceries through Siri and Shortcuts: the advertised App Shortcuts, the prompted `Add item` action, the iOS 27 voice add, the handoff of unknown names to the app, bounded waits, spoken failures and privacy-preserving logs. The `system-navigation` capability covers how a request opens a screen in the app, and `add-donations` covers what the app tells iOS about adds made on its own screens. The `app-shell` capability covers the `Siri & Shortcuts` section in Settings.

## Requirements

### Requirement: Advertised App Shortcuts
The app SHALL advertise exactly two App Shortcuts: `Add item` (symbol `plus`) and `Search catalog` (symbol `magnifyingglass`). `Open grocery list` SHALL remain callable for saved shortcuts and SHALL NOT be an App Shortcut. The app SHALL register its shortcuts once per launch, not on catalog or Home changes.

#### Scenario: App page in Shortcuts
- **WHEN** the user opens Milk & Bananas in the Shortcuts app
- **THEN** it lists `Add item` and `Search catalog`, and not `Open grocery list`

#### Scenario: Catalog edit
- **WHEN** the user adds a catalog item
- **THEN** the app does not register its shortcuts again

### Requirement: Shortcut phrases name the app
Every phrase SHALL include the app's name, using the spoken name defined in app-shell, and no item name. `Add item` SHALL use `Add an item in <app>`, `Add an item to <app>`, `Add to my grocery list in <app>`, `Add to my shopping list in <app>` and `Add groceries in <app>`. `Search catalog` SHALL use `Search my catalog in <app>` and `Open the catalog in <app>`.

#### Scenario: Spoken phrase
- **WHEN** the user says `Add to my shopping list in Milk and Bananas`
- **THEN** the app's `Add item` action runs and asks for the item name

### Requirement: Actions require an unlocked device
`Add item`, `Add grocery by voice`, `Search catalog` and `Open grocery list` SHALL each require local device authentication.

#### Scenario: Locked phone
- **WHEN** the user asks Siri to add a grocery while the phone is locked
- **THEN** iOS asks the user to unlock before the action runs

### Requirement: Add item inputs
`Add item` SHALL accept an optional `Item name` and an optional `Catalog item`. When no catalog item is given and the name is missing or blank, it SHALL then ask `What would you like to add?`. Its Shortcuts summary SHALL read `Add <catalog item> to groceries` when a catalog item is set, and `Add <item name> to groceries` otherwise. Repeated spaces and line breaks in a name SHALL collapse to single spaces.

#### Scenario: No input
- **WHEN** a shortcut runs `Add item` with no name and no catalog item
- **THEN** it asks `What would you like to add?` and uses the answer as the name

#### Scenario: Blank name
- **WHEN** a shortcut runs `Add item` with the name `   ` and no catalog item
- **THEN** it asks `What would you like to add?`

### Requirement: Add item description and order
Its Shortcuts description SHALL read `Add a remembered item to your selected Home, or create a new item in the app.` It SHALL wait for the home first and fail with the home failures below before asking anything.

#### Scenario: Add item description and order
- **WHEN** the user opens `Add item` in Shortcuts
- **THEN** its description reads `Add a remembered item to your selected Home, or create a new item in the app.`

### Requirement: Catalog matching
Both add actions SHALL match a name against the active remembered catalog items of the open home, ignoring case, diacritics, character width and extra whitespace. Exact matches SHALL outrank substring matches. Results SHALL be ordered by normalised name, then by item identifier.

#### Scenario: Exact match wins
- **WHEN** the catalog has `Milk` and `Oat milk` and the user asks to add `milk`
- **THEN** `Milk` is added without a question

### Requirement: Items that never match
Archived items, one-time groceries, items with a blank name and items whose category or stores do not resolve in the home SHALL NOT be matched as catalog items.

#### Scenario: Archived item
- **WHEN** the only item named `Rice` is archived and the user asks to add `rice`
- **THEN** Siri offers to create it in the app instead of adding the archived item

### Requirement: Number of matches
A single exact match SHALL be added without a question. A single match that equals the spoken name only in part SHALL first ask `Did you mean <name>?`; confirming SHALL add it, declining SHALL add nothing. More than 20 matches SHALL fail with `Several catalog items match. Please try a more specific item name.`

#### Scenario: One exact match
- **WHEN** the only matching catalog item is `Milk` and the user asks to add `milk`
- **THEN** `Milk` is added without a question

#### Scenario: One substring match
- **WHEN** the only matching catalog item is `Oat milk` and the user asks to add `milk`
- **THEN** Siri asks `Did you mean Oat milk?`, and `Oat milk` is added only if the user confirms

#### Scenario: Declined partial match
- **WHEN** the only matching catalog item is `Rice`, the user asks to add `ice` and answers no to `Did you mean Rice?`
- **THEN** nothing is added

#### Scenario: Too many matches
- **WHEN** 21 catalog items contain the spoken name and none equals it
- **THEN** the action fails with `Several catalog items match. Please try a more specific item name.` and adds nothing

### Requirement: Choosing between catalog items
When 2 to 20 items match, the action SHALL ask `Which catalog item do you mean?`. Each choice SHALL be titled `<name>, option <number>` and subtitled `<category> · <purchase rules>`. An item with no category SHALL show `Uncategorized`.

#### Scenario: Several matches
- **WHEN** the catalog has `Whole milk` and `Oat milk` and the user asks to add `milk`
- **THEN** Siri asks `Which catalog item do you mean?` with `Oat milk, option 1` and `Whole milk, option 2`

### Requirement: Siri purchase-rules subtitle
Purchase rules SHALL read `Any store` for an item that allows any store or has no saved stores, followed by `, ` and its saved store names when it has any; otherwise the saved store names. Names SHALL be sorted in code-point order (so case-sensitively), each archived store followed by ` (archived)`. Unlike list rows, a restricted item with no stores SHALL read `Any store` here, not `Unresolved purchase rules`, with ` (archived)` after an archived store.

#### Scenario: Siri purchase-rules subtitle
- **WHEN** Siri lists `Paper towels`, restricted to `costco` and `Aldi`
- **THEN** its subtitle names `Aldi, costco` in that order

#### Scenario: Any store subtitle
- **WHEN** Siri lists `Milk`, which may be bought at any store
- **THEN** its subtitle reads `Any store`

### Requirement: Saved shortcut catalog items
A saved shortcut's catalog item SHALL follow the item through renames and SHALL resolve only in the home it was made in. It SHALL NOT resolve once the item is archived. A search for catalog items SHALL use the catalog matching rules, and the app SHALL offer no catalog item suggestions. When both a name and a catalog item are given, the name SHALL be one that matches that item under the matching rules.

#### Scenario: Item from another home
- **WHEN** a saved shortcut holds an item from one home and another home is open
- **THEN** the item does not resolve and nothing is added to the open home

#### Scenario: Name and saved item disagree
- **WHEN** a saved shortcut supplies the catalog item `Milk` and the name `Eggs`
- **THEN** it fails with `The item name and selected catalog item do not match. Choose one item and try again.`

#### Scenario: Suggestions
- **WHEN** Shortcuts asks for suggested catalog items
- **THEN** the app returns none

### Requirement: Add replies
A successful add SHALL create one grocery with the catalog item's name, empty purchase notes, `Normal` urgency, no quantity and no person, and SHALL reply `Added <name> to your grocery list.` An item that already has a grocery on the list, including one in a cart, SHALL reply `<name> is already on your grocery list.` and change nothing. The reply SHALL follow the saved result. An item whose earlier grocery has been recorded as purchased for the home SHALL get a new grocery.

#### Scenario: New grocery
- **WHEN** the user asks to add `Rice`, which has catalog notes `Brown` and is not on the list
- **THEN** a grocery `Rice` with empty notes is saved, the item keeps `Brown`, and Siri replies `Added Rice to your grocery list.`

#### Scenario: Item in a cart
- **WHEN** `Milk` is in the cart with quantity 4 and marked `Urgent`, and the user asks to add `milk`
- **THEN** Siri replies `Milk is already on your grocery list.` and the quantity, urgency, notes and cart state stay as they were

### Requirement: Already-on-list rule
"Already on your grocery list" SHALL follow the shopper's own view of their list. A grocery that only the shopper's own held checkout hides SHALL be renewed as a re-add (see personal-checkout), and the action SHALL reply `Added <name> to your grocery list.`; `Add grocery by voice` SHALL return that grocery.

#### Scenario: Already-on-list rule
- **WHEN** the shopper's own checkout of `Milk` is held and they ask `Add item` for `Milk`
- **THEN** Siri replies `Added Milk to your grocery list.` and `Milk` is back on their Groceries list

### Requirement: One-time groceries are reported
When no catalog item has exactly the spoken name, and a one-time grocery on the list does, the action SHALL reply `<title> is already on your grocery list.` A one-time grocery SHALL be matched only on its whole name, and an exact catalog name SHALL outrank it. Substring catalog matches SHALL NOT outrank it. A one-time grocery SHALL never become a catalog suggestion.

#### Scenario: One-time grocery
- **WHEN** a one-time `Birthday candles` is on the list and the user asks to add `birthday candles`
- **THEN** Siri replies `Birthday candles is already on your grocery list.` and nothing changes

#### Scenario: Catalog has the exact name
- **WHEN** both a catalog item `Candles` and a one-time grocery `Candles` exist
- **THEN** the action adds or reports the catalog item `Candles`

### Requirement: Adds use the state captured before any question
The action SHALL record every candidate with its revision before asking anything. The add SHALL add nothing and fail with `Your Home or account changed. Please start the action again.` if the chosen item or its grocery changed, disappeared or was archived since, or if the home or account changed. Cancelling the action SHALL write nothing.

#### Scenario: Renamed during disambiguation
- **WHEN** an item is renamed while Siri is asking which item the user means
- **THEN** the add fails with `Your Home or account changed. Please start the action again.` and no grocery is created

#### Scenario: Cancelled question
- **WHEN** the user cancels at `Which catalog item do you mean?`
- **THEN** no grocery is created

### Requirement: Unknown names hand off to the app
An unknown name SHALL create nothing from Siri. When the app is not in front, the action SHALL ask `No catalog match for <name>. Continue in Milk & Bananas to create it?` and, once the user continues, SHALL queue the app's `New catalog item` editor for that name. If the user declines, nothing SHALL be queued. While another request is pending, the action SHALL fail before asking.

#### Scenario: New item
- **WHEN** the user asks `Add item` for `Space pears`, which is not in the catalog, and continues
- **THEN** the app opens `New catalog item` for `Space pears`, and nothing is saved until the user saves it

#### Scenario: Declined
- **WHEN** the user declines to continue
- **THEN** no editor is queued and nothing is saved

#### Scenario: Another request already pending
- **WHEN** a quick action or another handoff is pending and the user asks `Add item` or `Add grocery by voice` for `Space pears`
- **THEN** the action fails at once with `Finish or cancel the pending action in Milk & Bananas first.`, without asking to continue, whether or not the app is in front. Nothing is queued

### Requirement: Handoff prompt and reply per action
Both add actions SHALL ask to continue only when the app is not in front, and otherwise SHALL queue the editor directly. `Add item` SHALL then reply `Review <name> in the app, then save and add it.` `Add grocery by voice` SHALL reply `Review <name> in Milk & Bananas, then save and add it.` and return no reminder.

#### Scenario: Voice add with the app in front
- **WHEN** the app is in front and a voice add names an unknown item
- **THEN** the editor is queued without asking to continue

#### Scenario: Add item with the app in front
- **WHEN** the app is in front and `Add item` names `Space pears`, which is not in the catalog
- **THEN** `New catalog item` opens for `Space pears` without asking to continue

#### Scenario: Prompted add reply
- **WHEN** `Add item` hands off `Space pears`
- **THEN** it replies `Review Space pears in the app, then save and add it.`

### Requirement: A repeated unknown name is refused
While the editor for an unknown name is queued or open, another add of the same name, compared without case, diacritics or extra whitespace, in the same opened home SHALL fail with `That item is already open in Milk & Bananas. Save it there to add it to your list.` It SHALL NOT ask to continue or queue anything. Closing `Add to Groceries` or switching home SHALL end the refusal.

#### Scenario: Same name again
- **WHEN** the user asks for `space pears` while the `Space pears` editor is open
- **THEN** Siri replies `That item is already open in Milk & Bananas. Save it there to add it to your list.`

#### Scenario: After closing
- **WHEN** the user closes `Add to Groceries` and asks for `Space pears` again
- **THEN** Siri offers to continue in the app again

### Requirement: Voice add on iOS 27
On iOS 27 and later, in builds made with Xcode 27, the app SHALL support the system create-reminder action as `Add grocery by voice`, taking a free-form `Item name`, an optional `List` and an optional `Catalog choice`, which carries the item chosen when Siri asked `Which catalog item do you mean?`. It SHALL run in the background and bring the app forward only for an unknown name. It SHALL use the same matching, choice, reply and capture rules as `Add item`.

#### Scenario: Known item in the background
- **WHEN** a voice add names a catalog item while the app is in the background
- **THEN** the grocery is saved without opening the app

### Requirement: Voice add list
The app SHALL offer Siri one list, `Grocery List`, for the open home. A spoken list name SHALL resolve to it when it is `grocery list`, `my grocery list`, `the grocery list`, `shopping list`, `my shopping list`, `the shopping list`, `groceries`, `shopping`, `Milk and Bananas` or `Milk & Bananas`, ignoring case and extra whitespace. Any other name SHALL resolve to no list. A list from another home SHALL fail with `Your Home or account changed. Please start the action again.` and change nothing.

#### Scenario: App name as list
- **WHEN** the user asks to add bread to `Milk and Bananas`
- **THEN** the open home's grocery list is used

#### Scenario: Grocery list with a possessive
- **WHEN** the user asks to add bread to `my grocery list`
- **THEN** the open home's grocery list is used

#### Scenario: Another home's list
- **WHEN** a voice add names the list of a home that is not open
- **THEN** it fails and no grocery is created

### Requirement: Voice add declines scheduled reminders
Before waiting for the home to open, `Add grocery by voice` SHALL decline a request with a due date, recurrence or location trigger with `Milk & Bananas only keeps your grocery list, so it can’t set timed or location reminders. Ask again and choose Reminders.` and add nothing.

#### Scenario: Timed reminder
- **WHEN** the user asks Siri to remind them to buy milk at 5 pm in Milk & Bananas
- **THEN** Siri replies with that message and adds nothing

### Requirement: Voice add declines other reminder details
`Add grocery by voice` SHALL decline a note, set flag, image, tag, URL or section with `I can add a grocery name. Add notes or urgency in Milk & Bananas; attachments and tags aren’t supported.` and add nothing. The app SHALL offer Siri no locations or sections.

#### Scenario: Extra details
- **WHEN** the voice request includes a note
- **THEN** Siri replies with that message and adds nothing

### Requirement: Voice add returns the saved grocery
After adding or finding a grocery, `Add grocery by voice` SHALL return it as a reminder with its name, notes, `Urgent` flag and `Grocery List`, not completed and with no dates. Siri SHALL be able to look the reminder up again only while its home is open and the grocery is still outstanding for this shopper. The app SHALL suggest no reminders.

#### Scenario: Repeated voice add
- **WHEN** the same voice add runs twice
- **THEN** both runs return the same reminder and the list holds one grocery

#### Scenario: Another home opened
- **WHEN** Siri looks up a returned reminder after the user switched home
- **THEN** no reminder is returned

### Requirement: Bounded waits
Siri and Shortcuts adds and lookups SHALL wait at most 15 seconds for the stores to open, then fail with `Your Home is still opening. Open Milk & Bananas and try again.` Each store read or write SHALL wait at most 10 seconds, then fail with `Milk & Bananas didn’t respond in time. Open the app to check your grocery list.` Work abandoned by a timeout MAY still finish; repeating the add SHALL NOT create a second grocery for the same item.

#### Scenario: Home still opening
- **WHEN** the home is not ready after 15 seconds
- **THEN** Siri replies `Your Home is still opening. Open Milk & Bananas and try again.`

#### Scenario: Busy store
- **WHEN** the store does not answer a Siri add within 10 seconds
- **THEN** Siri replies `Milk & Bananas didn’t respond in time. Open the app to check your grocery list.`

### Requirement: Spoken failures for the home
When no home is available, the action SHALL fail with `Open Milk & Bananas and choose an available Home, then try again.` When the home or account changes during an action, including an account change caught by a store read, it SHALL fail with `Your Home or account changed. Please start the action again.`; the other requirements that name this message refer to this one.

#### Scenario: No home
- **WHEN** no home has been created or chosen
- **THEN** Siri replies `Open Milk & Bananas and choose an available Home, then try again.`

#### Scenario: Account changed during a read
- **WHEN** the iCloud account changes while Siri reads the catalog
- **THEN** Siri replies `Your Home or account changed. Please start the action again.`

### Requirement: Other failures never report success
When the grocery rules or the store reject a read or write for another reason, the action SHALL fail with `Milk & Bananas couldn’t update that item. Open the app to review your grocery list.`

#### Scenario: Duplicate groceries
- **WHEN** a matching catalog item has two active groceries
- **THEN** Siri replies `Milk & Bananas couldn’t update that item. Open the app to review your grocery list.` and changes nothing

#### Scenario: Write denied
- **WHEN** the home does not allow this person to write
- **THEN** the action fails with `You can’t change this Home. Ask the owner for editing access.` and no grocery is created

### Requirement: Siri logs omit grocery text
`Add item` and `Add grocery by voice` SHALL log their start and outcome at notice level, and their failures at error level, under subsystem `com.mggarofalo.shopping`, category `Siri`. Failures, including failed donations, SHALL be named only by error type, domain and code. Logs SHALL NOT contain grocery names.

#### Scenario: Failure log
- **WHEN** a Siri add of `Milk` fails
- **THEN** the log records the error's type, domain and code, and not `Milk`

#### Scenario: Declined reminder
- **WHEN** a timed reminder is declined
- **THEN** the log records `Spoken add finished: declined scheduledReminder`

### Requirement: Waiting for homes to load
Once the stores are open, a request SHALL keep waiting, within the 15-second bound, while the app is still loading homes (`Loading Homes…`), and SHALL continue once a home opens. When loading ends with no open home, including when discovery fails, it SHALL fail at once with `Open Milk & Bananas and choose an available Home, then try again.`

#### Scenario: Home opens during the wait
- **WHEN** Siri adds an item on a cold launch and the app is on `Loading Homes…` until the saved home opens 3 seconds later
- **THEN** the item is added to that home

#### Scenario: Homes still loading after 15 seconds
- **WHEN** the app is still on `Loading Homes…` 15 seconds after Siri asked
- **THEN** Siri replies `Your Home is still opening. Open Milk & Bananas and try again.`

#### Scenario: No home after loading
- **WHEN** loading ends on `Create a Home` while Siri waits
- **THEN** Siri replies at once `Open Milk & Bananas and choose an available Home, then try again.`

### Requirement: Spoken failures for names, access and stores
A blank name with no catalog item, after `Add item` has asked for it or in `Add grocery by voice`, SHALL add nothing and fail with `Say the name of an item to add, then try again.` A write the Home refuses because the member can only view it SHALL fail with `You can’t change this Home. Ask the owner for editing access.` A store that failed to open SHALL fail with `Milk & Bananas couldn’t open your grocery list. Open the app to see what went wrong.`

#### Scenario: Read-only member
- **WHEN** a member who can only view the Home asks Siri to add `Rice`
- **THEN** Siri replies `You can’t change this Home. Ask the owner for editing access.` and no grocery is created

#### Scenario: Store failed to open
- **WHEN** the grocery store fails to open while Siri waits for the home
- **THEN** Siri replies `Milk & Bananas couldn’t open your grocery list. Open the app to see what went wrong.`

#### Scenario: Blank voice name
- **WHEN** `Add grocery by voice` receives the name `  `
- **THEN** Siri replies `Say the name of an item to add, then try again.` and nothing is added
