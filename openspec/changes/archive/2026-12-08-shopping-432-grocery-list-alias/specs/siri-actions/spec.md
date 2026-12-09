## MODIFIED Requirements

### Requirement: Voice add list
The app SHALL offer Siri one list, `Grocery List`, for the open home. A spoken list name SHALL resolve to it when it is `grocery list`, `my grocery list`, `the grocery list`, `shopping list`, `my shopping list`, `the shopping list`, `groceries`, `shopping`, `Milk and Bananas` or `Milk & Bananas`, ignoring case and extra whitespace. Any other name SHALL resolve to no list. A list from another home SHALL fail with `Your Home or account changed. Please start the action again.` and change nothing.

#### Scenario: App name as list
- **WHEN** the user asks to add bread to `Milk and Bananas`
- **THEN** the open home's grocery list is used

#### Scenario: Grocery list with a possessive
- **WHEN** the user asks to add bread to `my grocery list`
- **THEN** the open home's grocery list is used

#### Scenario: Another home's list
- **WHEN** a voice add names the list of a home that is not open
- **THEN** it fails and no grocery is created
