# category-intelligence Specification

## Purpose

Covers on-device category suggestions in item editors and the category fill sheet on Groceries, both available only when Apple Intelligence is available. Suggestions never apply themselves.

## Requirements

### Requirement: Suggestions need Apple Intelligence
Category suggestions and category fill SHALL be offered only when the on-device Foundation Models system model reports itself available for the current locale on iOS 26 or later. In every other state (unsupported OS, ineligible device, Apple Intelligence off, model not ready, unsupported language) the `Suggest` button SHALL be disabled with the hint `Apple Intelligence is not available on this device`, the category fill button SHALL be hidden, and manual category choice SHALL keep working.

#### Scenario: Unsupported device
- **WHEN** the device is not eligible for Apple Intelligence
- **THEN** `Suggest` is disabled and the user can still pick a category manually

### Requirement: What a suggestion considers
A suggestion SHALL consider only the home's active categories, and SHALL use the names of active catalog items assigned to each category as that category's evidence. One-time groceries SHALL NOT be evidence. A request SHALL be refused with `There are too many active categories to make a recommendation.` when the home has more than 64 active categories. Item and evidence names SHALL be cut to 120 characters.

#### Scenario: One-time items ignored
- **WHEN** a one-time `Birthday candles` is in category Party and no catalog item is
- **THEN** a suggestion for `candles` has no evidence for Party

### Requirement: Name matching runs first
The app SHALL first try to match the item name against each category's evidence. Exactly one category holding an exact normalised name match SHALL be suggested; several exact matches SHALL produce no suggestion. Otherwise each category SHALL score its best evidence similarity, where whole-word containment in either direction scores 0.95 and other names score by Jaro-Winkler similarity; the best score SHALL be suggested only when it is at least 0.88 and leads the next category by at least 0.04.

#### Scenario: Close evidence
- **WHEN** Dairy holds `Greek yogurt` and the user asks for `greek yogurt`
- **THEN** Dairy is suggested without asking the model

### Requirement: The model proposes a category name
When name matching suggests nothing, the app SHALL ask the on-device model, without showing it the home's categories, for an ideal category name or an abstention, using greedy sampling and at most 30 tokens. A proposed name SHALL be 1 to 40 characters, at most 4 words, with no control characters. It SHALL map to an existing active category by exact normalised name, or else be offered as a new category.

#### Scenario: New category proposal
- **WHEN** the model proposes `Pet supplies` and the home has no such category
- **THEN** the picker shows `Pet supplies` as `New category` with `Create`

### Requirement: The user applies a suggestion
A suggestion SHALL never be applied automatically: the picker SHALL show an existing category with `Use` and a new category with `Create`. `Create` SHALL reuse an active category with the same normalised name if one exists, and otherwise create it, then select it. A pending or shown suggestion SHALL be discarded when the item name changes or the user picks another category, and a late result for an outdated request SHALL be ignored.

#### Scenario: Abstention
- **WHEN** neither name matching nor the model suggests a category
- **THEN** the picker shows `No recommendation` with `Choose a category below or leave this item uncategorized.`

#### Scenario: Failure
- **WHEN** the model request fails
- **THEN** the picker shows `Recommendation unavailable` with `Choose a category manually or try again.`

#### Scenario: Name changed while pending
- **WHEN** the user taps Suggest for `apples` and changes the name to `apple juice` before the result arrives
- **THEN** the result for `apples` is discarded

### Requirement: Category fill
When suggestions are available and Groceries is filtered to one active category, the toolbar SHALL offer `Suggest saved items for <category>`. Its sheet SHALL list up to 8 active catalog items in that category, sorted by name, that pass the current store filters and have no active grocery. The user SHALL choose items and tap `Add N`. With no candidates the sheet SHALL show `No Saved Items to Add`.

#### Scenario: Some skipped
- **WHEN** the user adds 3 suggested items and one was added to the list meanwhile
- **THEN** the sheet shows `Some Items Weren’t Added` with `Added 2. Skipped 1 because they changed or were already on the list.`

#### Scenario: None added
- **WHEN** every chosen item changed or was already on the list
- **THEN** the sheet shows `Couldn’t Add Items` and nothing is added

#### Scenario: Fill dairy
- **WHEN** Dairy is the category filter and `Butter` and `Cheese` are saved in Dairy but not on the list
- **THEN** the fill sheet lists Butter and Cheese, and adding both closes the sheet with the toast `Added 2 items`
