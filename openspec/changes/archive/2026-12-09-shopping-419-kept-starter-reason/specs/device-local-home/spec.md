## MODIFIED Requirements

### Requirement: Starter replacement never deletes on its own
If the user's home choice or account changes before deletion is prepared, the starter SHALL be kept. Relaunch SHALL never start a deletion. An interrupted or failed replacement SHALL be reviewable in Homes under `Starter Home replacement`. A starter kept without the user choosing Keep SHALL say why there: `<name> was kept because it changed.` or `<name> was kept because your Home choice changed.`

#### Scenario: Interrupted replacement
- **WHEN** the app is killed after the invited home opens but before the starter is deleted
- **THEN** after relaunch the starter still exists, and Homes shows `Starter Home replacement needs attention.`, `Your joined Home remains available. Review the original Home before continuing removal.`, `Review Again` and `Keep My Home`

#### Scenario: Review again
- **WHEN** the user taps `Review Again`
- **THEN** an alert asks `Remove empty “My Home”?` with `Rechecks this starter and the joined Home before continuing removal. Completed removal cannot be undone.`, `Cancel` and `Remove Starter Home`

#### Scenario: Keep after interruption
- **WHEN** the user taps `Keep My Home`
- **THEN** the starter stays and the status reads `My Home was kept.`

#### Scenario: Review or keep fails
- **WHEN** reviewing or keeping fails
- **THEN** the section shows `Couldn’t finish. Keep your Homes and check again.`

#### Scenario: Starter changed during the join
- **WHEN** `My Home` gains an item after the user chose to replace it and before it is removed
- **THEN** the starter stays and Homes reads `My Home was kept because it changed.`

#### Scenario: Home choice changed during the join
- **WHEN** the user opens another home before the starter's removal is prepared
- **THEN** the starter stays and Homes reads `My Home was kept because your Home choice changed.`
