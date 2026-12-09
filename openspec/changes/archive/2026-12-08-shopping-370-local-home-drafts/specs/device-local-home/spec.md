## MODIFIED Requirements

### Requirement: Rename the local home
Tapping `Name` SHALL open the `Rename home` sheet, which keeps a home-name draft under `editor-drafts`. Renaming SHALL apply only to the exact local home `Home Settings` was opened for, and SHALL be refused once that screen's presentation has been replaced.

#### Scenario: Rename
- **WHEN** the user enters `Cabin` in `Home name` (identifier `shopping.home.nameEditor`) and taps `Save home name`
- **THEN** the local home is named `Cabin` and the sheet closes

#### Scenario: Stale screen
- **WHEN** the app switched stores after `Home Settings` opened
- **THEN** the sheet says `This home is not currently writable. Your draft is retained.` and saving is disabled

#### Scenario: Rename fails
- **WHEN** saving the name fails
- **THEN** the sheet shows `Couldn’t rename home. Try again.`
