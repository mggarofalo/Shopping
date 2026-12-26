## MODIFIED Requirements

### Requirement: Tabs
The app SHALL open on the `Groceries` tab and SHALL offer three tabs: `Groceries`, `Catalog` and `Settings`. `In my cart` SHALL be reached from the `Groceries` tab, by a switch that shows an icon for the list and an icon for the cart and says `List` and `In my cart` to VoiceOver.

#### Scenario: Launch
- **WHEN** I open the app with a Home already on the device
- **THEN** the `Groceries` tab is selected and shows my list, and the `Catalog` and `Settings` tabs are offered

#### Scenario: In my cart
- **WHEN** I am on the `Groceries` tab
- **THEN** `In my cart` is one tap away without changing tabs

#### Scenario: Icons
- **WHEN** I am on the `Groceries` tab
- **THEN** the switch shows a list icon and a cart icon and no words
