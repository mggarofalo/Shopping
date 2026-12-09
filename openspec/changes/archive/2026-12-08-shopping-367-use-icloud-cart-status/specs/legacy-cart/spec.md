## ADDED Requirements

### Requirement: A Use iCloud copy creates no review
A `Use iCloud` copy of a device-only home (device-local-home) SHALL carry no old cart flag, so it SHALL create no old cart entry and no `Review old cart entries` link; the local source keeps its flags. Old cart review applies only to groceries already flagged in the store personal carts open.

#### Scenario: Carted grocery copied to iCloud
- **WHEN** a device-only home has `Milk` in its In cart and the user taps `Use iCloud`
- **THEN** the iCloud home lists `Milk` on Groceries, My cart is empty and no `Review old cart entries` link appears
