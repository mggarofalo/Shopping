## MODIFIED Requirements

### Requirement: Add store sheet notes
The `Add store` sheet SHALL show `Save store adds it to your household. The item is saved separately.` When the home is not available, it SHALL show `This household is unavailable. Your store draft is still here.` A running save SHALL NOT show that message.

#### Scenario: Home unreadable
- **WHEN** the home's grocery list stops being readable while the sheet is open
- **THEN** the sheet shows the unavailable message and Save is disabled

#### Scenario: Saving
- **WHEN** the user taps Save store and the save is running
- **THEN** Save and the `Existing stores` choices are disabled and the unavailable message is not shown
