## MODIFIED Requirements

### Requirement: Add item inputs
`Add item` SHALL accept an optional `Item name` and an optional `Catalog item`. When no catalog item is given and the name is missing or blank, it SHALL then ask `What would you like to add?`. Its Shortcuts summary SHALL read `Add <catalog item> to groceries` when a catalog item is set, and `Add <item name> to groceries` otherwise. Repeated spaces and line breaks in a name SHALL collapse to single spaces.

#### Scenario: No input
- **WHEN** a shortcut runs `Add item` with no name and no catalog item
- **THEN** it asks `What would you like to add?` and uses the answer as the name

#### Scenario: Blank name
- **WHEN** a shortcut runs `Add item` with the name `   ` and no catalog item
- **THEN** it asks `What would you like to add?`

### Requirement: Spoken failures for the home
When no home is available, the action SHALL fail with `Open Milk & Bananas and choose an available Home, then try again.` When the home or account changes during an action, including an account change caught by a store read, it SHALL fail with `Your Home or account changed. Please start the action again.`; the other requirements that name this message refer to this one.

#### Scenario: No home
- **WHEN** no home has been created or chosen
- **THEN** Siri replies `Open Milk & Bananas and choose an available Home, then try again.`

#### Scenario: Account changed during a read
- **WHEN** the iCloud account changes while Siri reads the catalog
- **THEN** Siri replies `Your Home or account changed. Please start the action again.`

### Requirement: Other failures never report success
When the grocery rules or the store reject a read or write for another reason, the action SHALL fail with `Milk & Bananas couldn’t update that item. Open the app to review your grocery list.`

#### Scenario: Duplicate groceries
- **WHEN** a matching catalog item has two active groceries
- **THEN** Siri replies `Milk & Bananas couldn’t update that item. Open the app to review your grocery list.` and changes nothing

#### Scenario: Write denied
- **WHEN** the home does not allow this person to write
- **THEN** the action fails with `You can’t change this Home. Ask the owner for editing access.` and no grocery is created

## ADDED Requirements

### Requirement: Spoken failures for names, access and stores
A blank name with no catalog item, after `Add item` has asked for it or in `Add grocery by voice`, SHALL add nothing and fail with `Say the name of an item to add, then try again.` A write the Home refuses because the member can only view it SHALL fail with `You can’t change this Home. Ask the owner for editing access.` A store that failed to open SHALL fail with `Milk & Bananas couldn’t open your grocery list. Open the app to see what went wrong.`

#### Scenario: Read-only member
- **WHEN** a member who can only view the Home asks Siri to add `Rice`
- **THEN** Siri replies `You can’t change this Home. Ask the owner for editing access.` and no grocery is created

#### Scenario: Store failed to open
- **WHEN** the grocery store fails to open while Siri waits for the home
- **THEN** Siri replies `Milk & Bananas couldn’t open your grocery list. Open the app to see what went wrong.`

#### Scenario: Blank voice name
- **WHEN** `Add grocery by voice` receives the name `  `
- **THEN** Siri replies `Say the name of an item to add, then try again.` and nothing is added
