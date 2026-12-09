## MODIFIED Requirements

### Requirement: What the copy contains
Copied groceries SHALL be in no cart and have no clear history, and each SHALL start as a new active grocery at revision 0. A copied grocery whose stored kind is blank or unknown SHALL be saved as remembered when it names a catalog item and as one-time otherwise.

#### Scenario: What the copy contains
- **WHEN** the local home has a carted grocery and a clear operation and the user taps `Use iCloud`
- **THEN** the copied grocery is in no cart and the iCloud home has no clear history

#### Scenario: Grocery from old data with no kind
- **WHEN** the local home has an `Apples` grocery for the catalog item `Apples` and a `Bread` grocery with no catalog item, both stored with a blank kind, and the user taps `Use iCloud`
- **THEN** the copied `Apples` is remembered, the copied `Bread` is one-time, and both are at revision 0
