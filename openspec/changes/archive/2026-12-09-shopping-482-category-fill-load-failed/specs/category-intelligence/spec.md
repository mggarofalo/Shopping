## MODIFIED Requirements

### Requirement: Category fill empty and failed states
After a successful read with no candidates, the sheet SHALL show `No Saved Items to Add`. A load failure SHALL show the alert `Couldn’t Load Suggestions` with `The current category and saved items could not be read.`, then that title and text in the sheet with `Try Again` (`shopping.category.fill.retry`) and `Add` disabled. If Apple Intelligence becomes unavailable while the sheet is open, the sheet SHALL close without a message.

#### Scenario: Nothing to add
- **WHEN** every saved item in the category is already on the list
- **THEN** the sheet shows `No Saved Items to Add` with `Every eligible <category> item is already on the list, or there are no saved items in this category yet.`

#### Scenario: Load failed
- **WHEN** the category and saved items could not be read and the user dismisses the alert
- **THEN** the sheet shows `Couldn’t Load Suggestions` with `Try Again`, not `No Saved Items to Add`, and `Try Again` reloads the candidates
