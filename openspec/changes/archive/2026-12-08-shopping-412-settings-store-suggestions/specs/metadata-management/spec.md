## ADDED Requirements

### Requirement: Offer existing stores in Settings Add store
The Settings `Add store` sheet SHALL list under `Existing stores` the home's stores whose name contains the typed text, matched as in the editor's `Add store` sheet. An active store SHALL read `Use <name>` and close the sheet without creating a store. An archived one SHALL read `Restore <name>`, restore it with a success haptic and close the sheet. Rename sheets SHALL show no suggestions.

#### Scenario: Restore instead of duplicating
- **WHEN** Publix is archived and the user types `pub` in Settings `Add store` and chooses `Restore Publix`
- **THEN** Publix is restored, no new store is created and the sheet closes

#### Scenario: Existing active store
- **WHEN** Costco is active and the user types `costco` in Settings `Add store`
- **THEN** the sheet offers `Use Costco`, and choosing it closes the sheet without creating a store
