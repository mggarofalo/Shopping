## MODIFIED Requirements

### Requirement: Checkout result
Confirming SHALL check out only the captured entries, without waiting for a network or the iPhone, and show a sheet titled `Result` with `Done`, reading `Checkout saved` with `N purchased.`, adding ` Household update will sync later.` when this device cannot publish the purchase yet. Captured entries that changed SHALL stay and be listed under `Left unchanged`. Purchased rows SHALL leave the cart at once.

#### Scenario: Partial checkout
- **WHEN** three items were captured and the iPhone changed one before confirmation
- **THEN** the result reads `2 purchased.` and lists the third under `Left unchanged`

#### Scenario: Every item changed
- **WHEN** all captured entries changed before confirmation
- **THEN** the result reads `Checkout saved` and `0 purchased.` and lists them under `Left unchanged`, and `Recently cleared` gains no entry
