## MODIFIED Requirements

### Requirement: Store selection is per device
The selected store SHALL be remembered on the device across launches and SHALL NOT change the store selected on any other device. One control SHALL clear the selection. When the selected store is deleted, the selection SHALL clear.

#### Scenario: Relaunch
- **WHEN** I select `Costco`, quit the app and open it again
- **THEN** `Costco` is still selected

#### Scenario: Cleared
- **WHEN** I clear the store selection
- **THEN** every listed item is shown and no row shows a padlock

#### Scenario: Selected store deleted
- **WHEN** `Aldi` is selected and I delete `Aldi` in Settings
- **THEN** no store is selected and every listed item is shown
