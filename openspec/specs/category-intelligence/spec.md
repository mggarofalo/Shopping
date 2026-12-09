# category-intelligence Specification

## Purpose

Covers on-device category suggestions in item editors and the category fill sheet on Groceries, both available only when Apple Intelligence is available. Suggestions never apply themselves.

## Requirements

### Requirement: Suggestions need Apple Intelligence
Category suggestions and category fill SHALL be offered only when the on-device Foundation Models system model reports itself available for the current locale on iOS 26 or later. In every other state (unsupported OS, ineligible device, Apple Intelligence off, model not ready, unsupported language) `Suggest` SHALL be disabled with the hint `Apple Intelligence is not available on this device`, the category fill button SHALL be hidden, and manual category choice SHALL keep working.

#### Scenario: Unsupported device
- **WHEN** the device is not eligible for Apple Intelligence
- **THEN** `Suggest` is disabled and the user can still pick a category

### Requirement: Asking for a suggestion
The catalog editor and the grocery editor SHALL show `Suggest` beside `Category`, labelled `Suggest category` (`shopping.category.recommendation`), with the hint `Uses Apple Intelligence on this device`. It SHALL be disabled while the item name is blank. While a request runs, a progress indicator labelled `Recommending category` (`shopping.category.recommendation.progress`) SHALL replace it.

#### Scenario: Blank name
- **WHEN** the item name is empty
- **THEN** `Suggest` is disabled

### Requirement: What a suggestion considers
A suggestion SHALL consider only the home's active categories, using the names of active catalog items in each as its evidence. One-time groceries SHALL NOT be evidence. Item and evidence names SHALL be cut to 120 characters. With more than 64 active categories the request SHALL be refused with `There are too many active categories to make a recommendation.`

#### Scenario: One-time items ignored
- **WHEN** a one-time `Birthday candles` is in category Party and no catalog item is
- **THEN** a suggestion for `candles` has no evidence for Party

### Requirement: Name matching runs first
The app SHALL first match the item name against each category's evidence. Exactly one category holding the same normalised name SHALL be suggested.

#### Scenario: Exact name
- **WHEN** only Dairy holds `Milk` and the user asks for `milk`
- **THEN** Dairy is suggested without asking the model

### Requirement: Similar names
With no exact match, each category SHALL score its best evidence, where whole-word containment in either direction scores 0.95 and other names score by Jaro-Winkler similarity; the best category SHALL be suggested only when it scores at least 0.88 and leads the next by at least 0.04. When several categories match exactly, or none passes these limits, the model SHALL be asked.

#### Scenario: Close evidence
- **WHEN** Dairy alone holds `Greek yogurt` and the user asks for `vanilla greek yogurt`
- **THEN** Dairy is suggested without asking the model

### Requirement: The model proposes a category name
When name matching suggests nothing, the app SHALL ask the on-device model, without showing it the home's categories, for an ideal category name or an abstention, using greedy sampling and at most 30 tokens. A proposed name SHALL be 1 to 40 characters, at most 4 words, with no control characters. It SHALL map to the one active category with the same normalised name, or else be offered as a new category. An invalid name, or a name that matches two active categories, SHALL be a failed request.

#### Scenario: Maps to an existing category
- **WHEN** the model proposes `frozen` and the home has `Frozen`
- **THEN** `Frozen` is shown as `Existing category`

### Requirement: Suggestion results
The result (`shopping.category.recommendation.result`) SHALL show an existing category as `Existing category` with `Use`, or a proposed one as `New category` with `Create` (button `shopping.category.recommendation.accept`).

#### Scenario: New category proposal
- **WHEN** the model proposes `Pet supplies` and the home has no such category
- **THEN** the editor shows `Pet supplies` as `New category` with `Create`

### Requirement: Abstention and failure results
An abstention SHALL show `No recommendation` with `Choose a category below or leave this item uncategorized.` A failed request SHALL show `Recommendation unavailable` with `Choose a category manually or try again.`, or `The current household categories could not be read.` when the categories could not be loaded.

#### Scenario: Abstention
- **WHEN** neither name matching nor the model suggests a category
- **THEN** the editor shows `No recommendation`

### Requirement: The user applies a suggestion
A suggestion SHALL never be applied automatically. `Use` SHALL select the category. `Create` SHALL reuse an active category with the same normalised name, or else create one, off the main actor, and select it if the item name and home are unchanged when it returns; repeated taps while it runs SHALL be ignored. The category SHALL exist even if the item editor is then cancelled.

#### Scenario: Create then cancel
- **WHEN** the user taps `Create` for `Pet supplies` and then cancels the item editor
- **THEN** the home has a `Pet supplies` category and the item is unchanged

#### Scenario: Name changed while creating
- **WHEN** the user taps `Create` for `Pet supplies` and changes the item name before it returns
- **THEN** the category exists, is not selected, and the editor says `The item name changed. Request another recommendation.`

### Requirement: Stale suggestions are discarded
A pending or shown suggestion SHALL be discarded when the item's normalised name changes or the user picks another category, and a late result or failure for an outdated request SHALL be ignored.

#### Scenario: Name changed while pending
- **WHEN** the user taps `Suggest` for `apples` and changes the name to `apple juice` before the result arrives
- **THEN** the result for `apples` is not shown

#### Scenario: Late failure after a name change
- **WHEN** the user taps `Suggest` for `apples`, changes the name to `apple juice`, and the request for `apples` then fails
- **THEN** the picker does not show `Choose a category manually or try again.`

### Requirement: Applying can fail
A suggestion that can no longer be applied SHALL change nothing and show `Recommendation unavailable` with the reason: `That category is no longer available. Request another recommendation.`, `The household changed. Request another recommendation.`, `Matching categories have conflicting identities. Choose one manually.` or `The category could not be created. Your item draft is unchanged.`

#### Scenario: Category archived before Use
- **WHEN** the suggested category is archived before the user taps `Use`
- **THEN** the selection is unchanged and the editor says `That category is no longer available. Request another recommendation.`

### Requirement: Category fill entry
When suggestions are available and Groceries is filtered to one active category, the toolbar SHALL offer `Suggest saved items for <category>` (`shopping.category.fill`) with the hint `Choose saved items to add to this category`.

#### Scenario: No category filter
- **WHEN** Groceries has no category filter
- **THEN** the button is not shown

### Requirement: Category fill candidates
The sheet, titled with the category name, SHALL show `Finding saved items…` and then up to 8 active catalog items in the category, sorted by name, that pass the selected, included and excluded store filters and have no grocery still on the list, judged as `Add to Groceries` judges it: with personal carts, a checked-out grocery is no longer on the list. Grocery search text and `Urgent only` SHALL NOT narrow the candidates.

#### Scenario: Fill dairy
- **WHEN** Dairy is the category filter and `Butter` and `Cheese` are saved in Dairy but not on the list
- **THEN** the sheet lists Butter and Cheese

#### Scenario: Purchased but unarchived grocery
- **WHEN** personal carts are set up and an item's grocery was checked out but is not yet archived
- **THEN** the item is offered again

### Requirement: Category fill empty and failed states
After a successful read with no candidates, the sheet SHALL show `No Saved Items to Add`. A load failure SHALL show the alert `Couldn’t Load Suggestions` with `The current category and saved items could not be read.`, then that title and text in the sheet with `Try Again` (`shopping.category.fill.retry`) and `Add` disabled. If Apple Intelligence becomes unavailable while the sheet is open, the sheet SHALL close without a message.

#### Scenario: Nothing to add
- **WHEN** every saved item in the category is already on the list
- **THEN** the sheet shows `No Saved Items to Add` with `Every eligible <category> item is already on the list, or there are no saved items in this category yet.`

#### Scenario: Load failed
- **WHEN** the category and saved items could not be read and the user dismisses the alert
- **THEN** the sheet shows `Couldn’t Load Suggestions` with `Try Again`, not `No Saved Items to Add`, and `Try Again` reloads the candidates

### Requirement: Category fill adding
Each candidate SHALL toggle between `Selected` and `Not selected`; none SHALL be selected at first. The confirm button (`shopping.category.fill.add`) SHALL read `Add` or `Add N`, be disabled with nothing selected, and add each chosen item with empty purchase notes and no person, with urgency `Urgent` when Groceries shows `Urgent only` and `Normal` otherwise.

#### Scenario: Nothing selected
- **WHEN** no candidate is selected
- **THEN** the confirm button reads `Add` and is disabled

#### Scenario: Fill under Urgent only
- **WHEN** Groceries shows `Urgent only` with the Dairy filter and the user adds `Butter` from category fill
- **THEN** the `Butter` grocery is `Urgent` and stays in view

### Requirement: Category fill skips and completion
An item that changed, whose category changed, or that is already on the list SHALL be skipped. While adding, the sheet SHALL NOT be swiped away. When every chosen item is added, the sheet SHALL close with the toast `Added 1 item` or `Added N items`. A partial add SHALL also show that Groceries toast for the items added, together with the alert below. An add refused because the home changed SHALL show `Couldn’t Add Items` with `The household changed. Open the suggestions again.`

#### Scenario: All added
- **WHEN** the user chooses Butter and Cheese and taps `Add 2`
- **THEN** both are added and the toast reads `Added 2 items`

#### Scenario: Some skipped
- **WHEN** the user adds 3 items and one was added to the list meanwhile
- **THEN** the sheet shows `Some Items Weren’t Added` with `Added 2. Skipped 1 because they changed or were already on the list.` and reloads

#### Scenario: None added
- **WHEN** every chosen item changed or is already on the list
- **THEN** the sheet shows `Couldn’t Add Items` with `Those items changed or are already on the list. Nothing was added.` and reloads

### Requirement: Category intelligence haptics
Tapping a suggestion's `Use` SHALL play a light haptic and a successful `Create` a success haptic. In the category fill sheet, toggling a candidate SHALL play a light haptic, and adding at least one item, including a partial add, a success haptic.

#### Scenario: Use a suggestion
- **WHEN** the user taps `Use` on a suggested category
- **THEN** the device plays a light haptic
