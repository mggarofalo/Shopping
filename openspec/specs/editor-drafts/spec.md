# editor-drafts Specification

## Purpose

Covers how unsaved editor values survive a home switch or relaunch: where drafts are kept, which editors keep them, when they are discarded, and how a stale editor is stopped from overwriting a newer one.

## Requirements

### Requirement: Drafts are scoped to one home
In account mode, the grocery, catalog, store, category, person and home-name editors SHALL save their unsaved values to `shopping.editorDraft.v1.<home namespace>.<editor>`, where the namespace is a SHA-256 digest of the account binding, container, environment, store, home root, household ID and list ID. Only editable values SHALL be saved, never managed objects or command tokens. A device-local home, in local or retained-local mode, has no home scope, so its editors SHALL keep no drafts.

#### Scenario: Switch while editing
- **WHEN** the user switches from one iCloud home to another while renaming a store, then returns to the first home
- **THEN** the rename draft is still there

#### Scenario: Device-local home
- **WHEN** the user quits the app while adding a grocery in the device-local home and relaunches
- **THEN** the add-grocery editor starts empty

#### Scenario: Another home
- **WHEN** the user leaves an unsaved new grocery in Home A and opens the add-grocery editor in Home B
- **THEN** Home B's editor starts empty

### Requirement: Drafts survive relaunch
A draft SHALL survive the app being quit, and the editor SHALL restore it when reopened in the same home.

#### Scenario: Relaunch while editing
- **WHEN** the user quits the app with an unsaved catalog item edit and relaunches in the same home
- **THEN** the catalog editor reopens with the unsaved values, and `Cancel` discards them

### Requirement: Ending an edit discards its draft
`Cancel` or `Save` SHALL delete the draft and every child draft stored under `<key>.`. A name-only editor (store, category, person or home name) dismissed in any way while its home is still open SHALL delete its draft. The grocery and catalog editors SHALL keep their draft when dismissed any other way, such as by swiping down.

#### Scenario: Cancel removes nested drafts
- **WHEN** the user cancels the grocery editor after starting a new store inside it
- **THEN** both the grocery draft and the nested store draft are deleted

#### Scenario: Name editor swiped away
- **WHEN** the user swipes down a category rename sheet in the open home
- **THEN** its draft is deleted

### Requirement: A stale editor cannot overwrite a newer draft
Opening an editor SHALL make any earlier copy of the same editor in the same home stale. A stale copy SHALL NOT save over or delete the newer draft.

#### Scenario: Stale editor finishes
- **WHEN** an older editor for the same draft is dismissed after a newer one was opened
- **THEN** the newer draft remains

### Requirement: Draft storage errors are shown
A name-only editor whose draft cannot be read or saved SHALL show an alert titled `Couldn’t retain this draft` with the error and `OK`.

#### Scenario: Unreadable draft
- **WHEN** a saved store-name draft cannot be decoded
- **THEN** the editor shows `Couldn’t retain this draft`
