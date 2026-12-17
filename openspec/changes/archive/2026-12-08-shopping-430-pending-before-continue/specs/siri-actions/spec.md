## MODIFIED Requirements

### Requirement: Unknown names hand off to the app
An unknown name SHALL create nothing from Siri. When the app is not in front, the action SHALL ask `No catalog match for <name>. Continue in Milk & Bananas to create it?` and, once the user continues, SHALL queue the app's `New catalog item` editor for that name. If the user declines, nothing SHALL be queued. While another request is pending, the action SHALL fail before asking.

#### Scenario: New item
- **WHEN** the user asks `Add item` for `Space pears`, which is not in the catalog, and continues
- **THEN** the app opens `New catalog item` for `Space pears`, and nothing is saved until the user saves it

#### Scenario: Declined
- **WHEN** the user declines to continue
- **THEN** no editor is queued and nothing is saved

#### Scenario: Another request already pending
- **WHEN** a quick action or another handoff is pending and the user asks `Add item` or `Add grocery by voice` for `Space pears`
- **THEN** the action fails at once with `Finish or cancel the pending action in Milk & Bananas first.`, without asking to continue, whether or not the app is in front. Nothing is queued
