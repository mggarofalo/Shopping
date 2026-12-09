## MODIFIED Requirements

### Requirement: Editor creation sheet states
The name field SHALL take focus, Save and the keyboard's Done SHALL do nothing while the name is blank, the home is unavailable or a save is running, `Cancel` and swipe-dismiss SHALL be disabled while saving, and a failure SHALL appear in the sheet in red with the draft kept.

#### Scenario: Blank name
- **WHEN** the field holds only spaces
- **THEN** Save is disabled

#### Scenario: Done on a blank name
- **WHEN** the `Add store` field holds only spaces and the user presses the keyboard's Done
- **THEN** nothing is saved and no error appears
