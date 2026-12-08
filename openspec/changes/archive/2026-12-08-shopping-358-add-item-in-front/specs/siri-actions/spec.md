## MODIFIED Requirements

### Requirement: Unknown names hand off to the app
An unknown name SHALL create nothing from Siri. When the app is not in front, the action SHALL ask `No catalog match for <name>. Continue in Milk & Bananas to create it?` and, once the user continues, SHALL queue the app's `New catalog item` editor for that name. If the user declines, nothing SHALL be queued.

#### Scenario: New item
- **WHEN** the user asks `Add item` for `Space pears`, which is not in the catalog, and continues
- **THEN** the app opens `New catalog item` for `Space pears`, and nothing is saved until the user saves it

#### Scenario: Declined
- **WHEN** the user declines to continue
- **THEN** no editor is queued and nothing is saved

#### Scenario: Another request already pending
- **WHEN** a quick action or another handoff is pending and the user asks `Add item` for `Space pears` with the app not in front
- **THEN** Siri asks to continue and, once the user continues, fails with `Finish or cancel the pending action in Milk & Bananas first.`; with the app in front, either add fails at once with that message. Nothing is queued

### Requirement: Handoff prompt and reply per action
Both add actions SHALL ask to continue only when the app is not in front, and otherwise SHALL queue the editor directly. `Add item` SHALL then reply `Review <name> in the app, then save and add it.` `Add grocery by voice` SHALL reply `Review <name> in Milk & Bananas, then save and add it.` and return no reminder.

#### Scenario: Voice add with the app in front
- **WHEN** the app is in front and a voice add names an unknown item
- **THEN** the editor is queued without asking to continue

#### Scenario: Add item with the app in front
- **WHEN** the app is in front and `Add item` names `Space pears`, which is not in the catalog
- **THEN** `New catalog item` opens for `Space pears` without asking to continue

#### Scenario: Prompted add reply
- **WHEN** `Add item` hands off `Space pears`
- **THEN** it replies `Review Space pears in the app, then save and add it.`
