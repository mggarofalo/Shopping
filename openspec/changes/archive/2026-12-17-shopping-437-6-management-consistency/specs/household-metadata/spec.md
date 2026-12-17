## MODIFIED Requirements

### Requirement: Delete a store or person only when unused
Delete SHALL permanently remove a store only when no catalog item and no one-time grocery refers to it, and a person only when no grocery is assigned to them. Archived items and cleared groceries SHALL count as references. A referenced record SHALL be archived instead. The app SHALL show which will happen before it acts. A confirmed archive SHALL never become a permanent delete, even if the references have gone.

#### Scenario: Unused store
- **WHEN** the user deletes a store that nothing refers to
- **THEN** an alert titled `Delete <name>?` says `This store has no catalog or one-time grocery references and will be removed.` and, after `Delete store`, the store is gone

#### Scenario: Store in use
- **WHEN** the user deletes a store that a catalog item is restricted to
- **THEN** an alert titled `Archive <name>?` says `This store is still used by saved items or groceries, so it cannot be permanently deleted. You can archive it instead and keep those purchase rules recoverable.` and offers `Archive store`, which is not styled as destructive, and `Cancel`

#### Scenario: Reference appears before a store delete is confirmed
- **WHEN** a grocery starts using the store after the alert appeared and the user taps `Delete store`
- **THEN** the store is archived and an alert titled `Store archived` says `A saved item or grocery began using <name>, so it was archived instead of permanently deleted.`

#### Scenario: Unused person
- **WHEN** the user deletes a person assigned to no groceries
- **THEN** a dialog titled `Delete <name>?` says `This person is not assigned to any groceries and can be deleted.` and offers `Delete person` and `Cancel`

#### Scenario: Person with assignments
- **WHEN** the user deletes a person assigned to groceries
- **THEN** a dialog titled `Archive <name>?` says `This person is assigned to groceries, so archiving keeps those assignments visible and recoverable.` and offers `Archive person`, which is not styled as destructive, and `Cancel`

#### Scenario: Assignment appears before a person delete is confirmed
- **WHEN** a grocery is assigned to the person after the dialog appeared and the user taps `Delete person`
- **THEN** the person is archived and an alert titled `Person archived` says `A grocery was assigned to <name>, so they were archived instead of permanently deleted.`

#### Scenario: Delete an archived person who is still assigned
- **WHEN** the user deletes an archived person who is assigned to groceries
- **THEN** a dialog titled `Can’t delete <name>` says `Groceries are still assigned to this archived person, so they must stay archived to keep those assignments visible.` and offers only `OK`, and the person is unchanged

#### Scenario: Delete an archived store that is still in use
- **WHEN** the user deletes an archived store that a catalog item refers to
- **THEN** an alert titled `Can’t delete <name>` says `Saved items or groceries still use this archived store, so it must stay archived to keep their purchase rules recoverable.` and offers only `OK`, and the store's revision does not change
