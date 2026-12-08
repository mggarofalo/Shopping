## MODIFIED Requirements

### Requirement: Drafts are scoped to one home
In account mode, the grocery, catalog, store, category, person, home-name and invitation-name editors SHALL save their unsaved values to `shopping.editorDraft.v2.<home namespace>.<editor>`, where the namespace is a SHA-256 digest of the account binding, container, environment, store, home root, household ID and list ID. Only editable values SHALL be saved, never managed objects or command tokens. Drafts under the earlier `v1` prefix SHALL be deleted at launch.

#### Scenario: Switch while editing
- **WHEN** the user switches from one iCloud home to another while renaming a store, then returns to the first home
- **THEN** the rename draft is still there

#### Scenario: Device-local home
- **WHEN** the user quits the app while adding a grocery in the device-local home and relaunches
- **THEN** the add-grocery editor starts empty

#### Scenario: Another home
- **WHEN** the user leaves an unsaved new grocery in Home A and opens the add-grocery editor in Home B
- **THEN** Home B's editor starts empty

### Requirement: Ending an edit discards its draft
`Cancel` or `Save` SHALL delete the draft and every child draft stored under `<key>.`. Any editor dismissed in any way while its home is still open, including by swiping down, SHALL delete its draft, so a draft survives only a quit, crash or home switch while the editor is open.

#### Scenario: Cancel removes nested drafts
- **WHEN** the user cancels the grocery editor after starting a new store inside it
- **THEN** both the grocery draft and the nested store draft are deleted

#### Scenario: Name editor swiped away
- **WHEN** the user swipes down a category rename sheet in the open home
- **THEN** its draft is deleted

#### Scenario: Grocery editor swiped away
- **WHEN** the user changes a grocery's notes, swipes the editor down and opens it again
- **THEN** the saved notes are shown

### Requirement: Save and Add keeps the draft
The catalog editor's `Save and Add to List` SHALL keep the draft, now naming the saved item, until the add completes, is cancelled or its review is dismissed; if the add fails, the draft stays until the editor is dismissed.

#### Scenario: Save and Add keeps the draft
- **WHEN** the user taps `Save and Add to List` and the add fails
- **THEN** the editor stays open and its draft is kept until the editor is dismissed

## ADDED Requirements

### Requirement: A draft never restores over changed values
Each draft SHALL record the values its editor opened with. When the editor opens again and starts from different values, because the record changed on this or another device or a different name was prefilled, the draft SHALL be discarded and the editor SHALL show the values it opened with.

#### Scenario: Edited on another device
- **WHEN** the app quits with an unsaved edit to `Milk`'s notes, another device then changes `Milk`'s quantity, and the user reopens `Milk`
- **THEN** the editor shows the new saved values and the old draft is gone

#### Scenario: Unchanged record
- **WHEN** the app quits with an unsaved edit to `Milk`'s notes and the user reopens `Milk` after relaunch with nothing changed
- **THEN** the unsaved notes are restored
