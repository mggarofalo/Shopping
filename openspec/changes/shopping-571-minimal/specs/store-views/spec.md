## MODIFIED Requirements

### Requirement: Store summary
A list, cart or catalog row for an item restricted to stores SHALL end with a store summary: the names of its stores. A row for an item with no store restriction SHALL show no store summary. VoiceOver SHALL read `Any store` for an item with no store restriction, and SHALL read the complete summary even when the visible text is shortened to fit.

#### Scenario: Unrestricted item
- **WHEN** `Milk` has no store restriction
- **THEN** its row shows no store summary and VoiceOver reads `Any store`

#### Scenario: Two stores
- **WHEN** `Coffee` is restricted to `Costco` and `Trader Joe's`
- **THEN** its row ends with both store names

### Requirement: Store selection is per device
The selected store SHALL be remembered on the device across launches and SHALL NOT change the store selected on any other device. One control SHALL clear the selection. When the selected store is deleted, the selection SHALL clear.

#### Scenario: Relaunch
- **WHEN** I select `Costco`, quit the app and open it again
- **THEN** `Costco` is still selected

#### Scenario: Cleared
- **WHEN** I clear the store selection
- **THEN** every listed item is shown

#### Scenario: Selected store deleted
- **WHEN** `Aldi` is selected and I delete `Aldi` in Settings
- **THEN** no store is selected and every listed item is shown

## REMOVED Requirements

### Requirement: Only buy here padlock
**Reason**: The user, on seeing rows that print a store only for a restricted item: "also we don't need a lock icon with what we're showing for the store list now". A row that ends with one store name already says the item is bought only there.
**Migration**: None. The store summary of a row is unchanged. The Watch row's padlock in `watch` is left for the Watch milestone, where a row shows no store names.
