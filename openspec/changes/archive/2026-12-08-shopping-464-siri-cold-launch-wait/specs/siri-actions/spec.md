## REMOVED Requirements

### Requirement: No waiting after the stores open
**Reason**: Siri failed at once while homes were still loading on a cold launch (SHOPPING-464).
**Migration**: Replaced by `Waiting for homes to load`.

## ADDED Requirements

### Requirement: Waiting for homes to load
Once the stores are open, a request SHALL keep waiting, within the 15-second bound, while the app is still loading homes (`Loading Homes…`), and SHALL continue once a home opens. When loading ends with no open home, including when discovery fails, it SHALL fail at once with `Open Milk & Bananas and choose an available Home, then try again.`

#### Scenario: Home opens during the wait
- **WHEN** Siri adds an item on a cold launch and the app is on `Loading Homes…` until the saved home opens 3 seconds later
- **THEN** the item is added to that home

#### Scenario: Homes still loading after 15 seconds
- **WHEN** the app is still on `Loading Homes…` 15 seconds after Siri asked
- **THEN** Siri replies `Your Home is still opening. Open Milk & Bananas and try again.`

#### Scenario: No home after loading
- **WHEN** loading ends on `Create a Home` while Siri waits
- **THEN** Siri replies at once `Open Milk & Bananas and choose an available Home, then try again.`
