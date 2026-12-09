## MODIFIED Requirements

### Requirement: Already-on-list rule
"Already on your grocery list" SHALL follow the shopper's own view of their list. A grocery that only the shopper's own held checkout hides SHALL be renewed as a re-add (see personal-checkout), and the action SHALL reply `Added <name> to your grocery list.`; `Add grocery by voice` SHALL return that grocery.

#### Scenario: Already-on-list rule
- **WHEN** the shopper's own checkout of `Milk` is held and they ask `Add item` for `Milk`
- **THEN** Siri replies `Added Milk to your grocery list.` and `Milk` is back on their Groceries list
