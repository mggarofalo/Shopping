## ADDED Requirements

### Requirement: Groceries toasts are announced once
Groceries SHALL NOT post its own accessibility announcement for a message it shows as a toast; the toast system's announcement (app-shell, "Toast accessibility") SHALL be the only one.

#### Scenario: Category move
- **WHEN** VoiceOver is on and the user saves `Milk` into another category
- **THEN** VoiceOver announces `Milk moved to Dairy.` once

#### Scenario: Category move under filters
- **WHEN** the moved item is hidden by the current filters
- **THEN** VoiceOver announces only the toast's message, `Milk moved to Dairy. Current filters hide this item.`
