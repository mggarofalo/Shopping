## MODIFIED Requirements

### Requirement: Restore cleared items
`Restore items` SHALL be enabled when the home accepts changes, the checkout purchased something that is not all restored, and no edit or action is in flight. It SHALL confirm with `Restore your cleared items?` and `Newer changes will be kept. Other shoppers’ carts are unchanged.`, offering `Restore items` and `Cancel`, then show `Restore saved` with `N restored; M skipped.` (adding ` Household update will sync later.` when it cannot be published yet) and skipped names under `Left unchanged`.

#### Scenario: Changed since checkout
- **WHEN** the shopper restores a checkout of two items, one of which was added to the cart again since
- **THEN** one entry returns and the result reads `1 restored; 1 skipped.`

#### Scenario: Offline restore
- **WHEN** the shopper restores with no network
- **THEN** restored entries available at the selected store are back in the cart at once

#### Scenario: Read-only home
- **WHEN** the home is read-only
- **THEN** the history is listed and `Restore items` is disabled

#### Scenario: Already restored elsewhere
- **WHEN** the checkout is restored on iPhone while the Watch's `Restore your cleared items?` confirmation is open, and the shopper then taps `Restore items`
- **THEN** nothing is restored and the alert reads `This purchase was already restored.`
