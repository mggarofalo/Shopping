# app-navigation Specification

## Purpose

Covers where each screen of the iPhone app is found, and what the app shows when the Home on the device cannot be read. The screens themselves are covered by their own capabilities.

## Requirements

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

### Requirement: A Home that cannot be read
When a Home is on the device and the app cannot read it, the app SHALL say that the Home could not be opened and SHALL NOT show an empty Home or an empty list in its place. The app SHALL leave what is on the device unchanged.

#### Scenario: Damaged Home
- **WHEN** I open the app and the Home on the device is damaged
- **THEN** I am told the Home could not be opened, and no empty list is shown

#### Scenario: Nothing is overwritten
- **WHEN** the app has told me the Home could not be opened and I quit it
- **THEN** what was on the device is still there, unchanged
