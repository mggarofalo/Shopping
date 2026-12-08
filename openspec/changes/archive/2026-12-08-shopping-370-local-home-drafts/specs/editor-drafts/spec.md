## MODIFIED Requirements

### Requirement: Drafts are scoped to one home
Every editor (grocery, catalog, store, category, person, home name, invitation name) SHALL save its unsaved values to `shopping.editorDraft.v2.<home namespace>.<editor>`: for an iCloud home a SHA-256 digest of account binding, container, environment, store, home root, household and list IDs; for the device-local home `local:<household ID>:<list ID>`. Only editable values SHALL be saved, never managed objects or command tokens. Drafts under the earlier `v1` prefix SHALL be deleted at launch.

#### Scenario: Switch while editing
- **WHEN** the user switches from one iCloud home to another while renaming a store, then returns to the first home
- **THEN** the rename draft is still there

#### Scenario: Device-local home
- **WHEN** the user quits the app while adding a grocery in the device-local home and relaunches
- **THEN** the add-grocery editor restores the unsaved grocery

#### Scenario: Another home
- **WHEN** the user leaves an unsaved new grocery in Home A and opens the add-grocery editor in Home B
- **THEN** Home B's editor starts empty

## REMOVED Requirements

### Requirement: No drafts in the device-local home
**Reason**: The user decided drafts work the same in device-only and iCloud homes (SHOPPING-370).
**Migration**: The device-local home's drafts use the `local:<household ID>:<list ID>` namespace in "Drafts are scoped to one home".
