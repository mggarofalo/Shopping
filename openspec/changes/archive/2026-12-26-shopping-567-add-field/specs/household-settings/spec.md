## ADDED Requirements

### Requirement: Several entries in a row
The add field for stores, categories and people SHALL keep the keyboard up across Return, without dropping and raising it, and SHALL be empty after each add, so that several entries can be typed in a row. Return on an empty field SHALL put the keyboard away.

#### Scenario: Two stores in a row
- **WHEN** I tap the add field under Stores, type `Aldi`, press Return, type `Lidl` and press Return
- **THEN** `Aldi` and `Lidl` are stores and the keyboard rose once
